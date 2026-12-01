require "test_helper"
require_relative "../support/editorial_fixture"

class MediaIntegrityTest < ActiveSupport::TestCase
  setup do
    @root = Pathname.new(Dir.mktmpdir("hub-media-integrity-"))
    @source = @root.join("source")
    @objects = @root.join("objects")
    FileUtils.mkdir_p([ @source, @objects ])
    @fixture = EditorialFixture.new(@source)
    @entry = @fixture.manifest.fetch("files").find { |entry| entry.fetch("path") == "assets/photo.png" }
    @store = Knowledge::MediaStore.new(root: @objects, check: -> { })
  end

  teardown do
    FileUtils.chmod_R(0o700, @root)
    FileUtils.remove_entry(@root)
  end

  test "objects preserve bytes deduplicate and are verified before reuse" do
    result = capture
    path = @objects.join(@entry.fetch("sha256"))
    assert_equal "objects/#{@entry.fetch('sha256')}", result.fetch("path")
    assert_equal EditorialFixture.png, File.binread(path)
    assert_equal 0, File.stat(path).mode & 0o222
    original = [ File.stat(path).ino, File.mtime(path) ]
    assert_equal result, capture
    assert_equal original, [ File.stat(path).ino, File.mtime(path) ]
    assert_equal [ @entry.fetch("sha256") ], Dir.children(@objects)
    File.chmod(0o600, path)
    File.binwrite(path, "corrupted")
    error = assert_raises(Knowledge::Failure) { capture }
    assert_equal "invalid_media", error.code
  end

  test "declared MIME extension checksums and byte counts must match the bytes" do
    error = assert_raises(Knowledge::Failure) { capture(content_type: "application/pdf") }
    assert_equal "invalid_media", error.code
    File.binwrite(@source.join("assets/photo.png"), "%PDF-1.4\n%%EOF\n")
    @fixture.seal!
    @entry = @fixture.manifest.fetch("files").find { |entry| entry.fetch("path") == "assets/photo.png" }
    error = assert_raises(Knowledge::Failure) { capture(content_type: "application/pdf") }
    assert_equal "invalid_media", error.code
    File.binwrite(@source.join("assets/photo.png"), EditorialFixture.png(99))
    error = assert_raises(Knowledge::Failure) { capture }
    assert_equal "invalid_media", error.code
    assert_empty Dir.children(@objects)
  end

  test "symlinks intermediate escapes and paths outside the inventory cannot be captured" do
    original = @source.join("assets/photo.png")
    File.unlink(original)
    File.symlink(@root.join("outside"), original)
    File.binwrite(@root.join("outside"), EditorialFixture.png)
    assert_raises(Knowledge::Failure) { capture }
    File.unlink(original)
    File.rename(@source.join("assets"), @root.join("asset-original"))
    File.symlink(@root.join("asset-original"), @source.join("assets"))
    assert_raises(Knowledge::Failure) { capture }
    @entry["path"] = "../outside"
    assert_raises(Knowledge::Failure) { capture }
    assert_empty Dir.children(@objects)
  end

  test "an interrupted multi block read cannot publish a partial object" do
    @fixture.write("assets/photo.png", EditorialFixture.png + "x" * (Knowledge::FileTree::BLOCK_SIZE * 3), "asset")
    @fixture.seal!
    @entry = @fixture.manifest.fetch("files").find { |entry| entry.fetch("path") == "assets/photo.png" }
    calls = 0
    @store = Knowledge::MediaStore.new(root: @objects, check: lambda {
      calls += 1
      raise Knowledge::Failure.new(:build_cancelled) if calls == 2
    })
    error = assert_raises(Knowledge::Failure) { capture }
    assert_equal "build_cancelled", error.code
    assert_empty Dir.children(@objects)
    @store = Knowledge::MediaStore.new(root: @objects, check: -> { })
    capture
    assert_equal Digest::SHA256.file(@source.join("assets/photo.png")).hexdigest,
      Digest::SHA256.file(@objects.join(@entry.fetch("sha256"))).hexdigest
  end

  test "a symbolic link in the object store is never adopted or followed" do
    File.binwrite(@root.join("outside"), EditorialFixture.png)
    File.symlink(@root.join("outside"), @objects.join(@entry.fetch("sha256")))
    assert_raises(Knowledge::Failure) { capture }
    assert_equal EditorialFixture.png, File.binread(@root.join("outside"))
  end

  test "all declared media families are identified from bytes without filename hints" do
    samples = {
      "image/jpeg" => [ "jpg", "\xff\xd8\xff\xe0\x00\x10JFIF\x00".b ],
      "image/png" => [ "png", EditorialFixture.png ],
      "image/webp" => [ "webp", "RIFF\x16\x00\x00\x00WEBPVP8L\x05\x00\x00\x00\x2f\x00\x00\x00\x00".b ],
      "image/gif" => [ "gif", "GIF89a\x01\x00\x01\x00".b ],
      "image/avif" => [ "avif", [ 24 ].pack("N") + "ftypavif\x00\x00\x00\x00avifmif1" ],
      "video/mp4" => [ "mp4", [ 24 ].pack("N") + "ftypisom\x00\x00\x00\x00isommp42" ],
      "video/webm" => [ "webm", "\x1a\x45\xdf\xa3\x87\x42\x82\x84webm\x86\x85V_VP9".b ],
      "audio/mpeg" => [ "mp3", "ID3\x04\x00\x00\x00\x00\x00\x00".b ],
      "audio/ogg" => [ "ogg", "OggS" + "\x00" * 24 + "\x01vorbis" ],
      "application/pdf" => [ "pdf", "%PDF-1.4\n%%EOF\n" ]
    }
    samples.each do |type, (extension, bytes)|
      path = "assets/sample.#{extension}"
      @fixture.write(path, bytes, "asset")
      @fixture.seal!
      @entry = @fixture.manifest.fetch("files").find { |entry| entry.fetch("path") == path }
      object = capture(content_type: type)
      assert_equal type, object.fetch("contentType")
      assert_equal bytes, File.binread(@objects.join(object.fetch("sha256")))
      @store.verify!(object)
    end
  end

  test "reuse cannot relabel an object using a different MIME or extension" do
    capture
    @fixture.write("assets/disguised.gif", EditorialFixture.png, "asset")
    @fixture.seal!
    @entry = @fixture.manifest.fetch("files").find { |entry| entry.fetch("path") == "assets/disguised.gif" }
    error = assert_raises(Knowledge::Failure) { capture(content_type: "image/gif") }
    assert_equal "invalid_media", error.code
  end

  test "failed reads disk exhaustion and damaged copy output leave no finalized object" do
    [ IOError, Errno::ENOSPC ].each do |failure|
      interrupted = Class.new(Knowledge::FileTree) do
        define_method(:transfer) do |_path, limit:, output:, &block|
          output.write("partial")
          raise failure
        end
      end
      interrupted.open(@source) do |tree|
        error = assert_raises(failure == IOError ? Knowledge::Failure : failure) do
          @store.capture!(tree: tree, entry: @entry, content_type: "image/png")
        end
        assert_equal "invalid_media", error.code if error.is_a?(Knowledge::Failure)
      end
      assert_empty Dir.children(@objects)
    end
    corrupted = Class.new(Knowledge::FileTree) do
      def transfer(_path, limit:, output:, &block)
        output.write(EditorialFixture.png(99))
        [ limit, Digest::SHA256.hexdigest(EditorialFixture.png) ]
      end
    end
    corrupted.open(@source) do |tree|
      error = assert_raises(Knowledge::Failure) { @store.capture!(tree: tree, entry: @entry, content_type: "image/png") }
      assert_equal "invalid_media", error.code
    end
    assert_empty Dir.children(@objects)
  end

  private
    def capture(content_type: "image/png")
      Knowledge::FileTree.open(@source) do |tree|
        @store.capture!(tree: tree, entry: @entry, content_type: content_type)
      end
    end
end
