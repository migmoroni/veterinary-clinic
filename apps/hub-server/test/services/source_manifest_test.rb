require "test_helper"
require_relative "../support/source_fixture"

class SourceManifestTest < ActiveSupport::TestCase
  setup do
    @root = Dir.mktmpdir("hub-source-seal-")
    @fixture = SourceFixture.new(@root)
  end

  teardown { FileUtils.remove_entry(@root) }

  test "sealing updates byte descriptors atomically without changing records or identities" do
    path = @fixture.root.join("records/translation.json")
    data = JSON.parse(File.read(path))
    data.first["summary"] = "Texto atualizado."
    bytes = JSON.pretty_generate(data) + "\n"
    File.write(path, bytes)
    digest = Knowledge::SourceManifest.new(root: @root).seal!
    assert_not_equal @fixture.digest, digest
    assert_equal bytes, File.read(path)
    report = Knowledge::SourceAudit.new(root: @root).call
    assert_equal digest, report.fetch("sourceDigest")
    assert_equal @fixture.records.fetch("product").size, report.fetch("rows").fetch("product")
    assert_equal [ "source.json", *@fixture.file_kinds.keys ].sort, Dir.glob(File.join(@root, "**/*")).select { |p| File.file?(p) }.map { |p| Pathname.new(p).relative_path_from(@fixture.root).to_s }.sort
  end

  test "unknown files malformed records and symlinks preserve the sealed inventory" do
    original = File.binread(@fixture.root.join("source.json"))
    File.write(@fixture.root.join("extra.json"), "[]")
    assert_raises(Knowledge::Failure) { Knowledge::SourceManifest.new(root: @root).seal! }
    File.unlink(@fixture.root.join("extra.json"))
    File.write(@fixture.root.join("records/product.json"), "[]")
    assert_raises(Knowledge::Failure) { Knowledge::SourceManifest.new(root: @root).seal! }
    @fixture.write!
    File.unlink(@fixture.root.join("assets/reference.pdf"))
    File.symlink("/etc/hosts", @fixture.root.join("assets/reference.pdf"))
    assert_raises(Knowledge::Failure) { Knowledge::SourceManifest.new(root: @root).seal! }
    assert_equal original, File.binread(@fixture.root.join("source.json"))
    assert_empty Dir.children(@root).select { |name| name.start_with?(".source-") }
  end
end
