module Knowledge
  class EditorialProjection
    KINDS = %w[documents assets media document_entities document_assets].freeze

    def initialize(root:, manifest:, records:, stage:, objects_root:, locales:, check:)
      @root = root
      @manifest = manifest
      @records = records
      @stage = stage
      @directory = stage.join(".editorial")
      @locales = locales
      @check = check
      @store = MediaStore.new(root: objects_root, check: check)
      @objects = {}
      @schemas = KINDS.to_h { |kind| [ kind, Contracts.schema("editorial").ref("#/$defs/#{kind}") ] }
    end

    def prepare!
      @directory.mkdir(0o700)
      @store.remove_temporary_files!
      @files = KINDS.to_h { |kind| [ kind, File.open(@directory.join("#{kind}.jsonl"), "wx", 0o600) ] }
      @counts = KINDS.index_with(0)
      files = @manifest.fetch("files").index_by { |entry| entry.fetch("path") }
      FileTree.open(@root) do |tree|
        prepare_media!(tree, files)
        prepare_documents!(tree, files)
      end
      @files.each_value { |file| file.fsync; file.close }
      @descriptors = KINDS.map do |kind|
        path = @directory.join("#{kind}.jsonl")
        { "kind" => kind, "path" => path.basename.to_s, "bytes" => path.size,
          "sha256" => Digest::SHA256.file(path).hexdigest, "rows" => @counts.fetch(kind) }
      end
      write_manifest!
      index = { "version" => 1, "producerVersions" => {
        "ruby" => RUBY_VERSION, "commonmarker" => Commonmarker::VERSION,
        "marcel" => Gem.loaded_specs.fetch("marcel").version.to_s },
        "files" => @descriptors, "mediaManifest" => @media_descriptor }
      Contracts.validate!("editorial", index, code: :invalid_pipeline_result)
      bytes = JSON.generate(index)
      write_file!(@directory.join("editorial.json"), bytes)
      @digest = Digest::SHA256.hexdigest(bytes)
    ensure
      @files&.each_value { |file| file.close unless file.closed? }
    end

    def verify!(report)
      raise Failure.new(:invalid_pipeline_result) unless report.fetch("mediaManifest") == @media_descriptor
      FileTree.open(@stage) do |tree|
        unless tree.transfer("media.json", limit: @media_descriptor.fetch("bytes")) == @media_descriptor.values_at("bytes", "sha256")
          raise Failure.new(:invalid_pipeline_result)
        end
      end
      FileTree.open(@directory) do |tree|
        unless Digest::SHA256.hexdigest(tree.read("editorial.json", limit: FileTree::JSON_LIMIT)) == @digest &&
            tree.files == [ "editorial.json", *@descriptors.map { |entry| entry.fetch("path") } ].sort
          raise Failure.new(:invalid_pipeline_result)
        end
        @descriptors.each do |entry|
          unless tree.transfer(entry.fetch("path"), limit: entry.fetch("bytes")) { @check.call } == entry.values_at("bytes", "sha256")
            raise Failure.new(:invalid_pipeline_result)
          end
        end
      end
      @objects.each_value { |descriptor| @store.verify!(descriptor) }
      report.fetch("artifacts").each do |artifact|
        @check.call
        SQLite3::Database.new(@stage.join(artifact.fetch("path")).to_s, readonly: true) do |database|
          database.execute("PRAGMA trusted_schema = OFF")
          verify_tables!(database, artifact.fetch("locale"))
        end
      end
      FileUtils.remove_entry_secure(@directory)
    rescue Failure => error
      raise if %w[invalid_pipeline_result invalid_media build_cancelled build_timeout build_resource_limit].include?(error.code)
      raise Failure.new(:invalid_pipeline_result)
    rescue SQLite3::Exception, SystemCallError
      raise Failure.new(:invalid_pipeline_result)
    end

    private
      def emit(kind, row)
        @check.call
        raise Failure.new(:invalid_pipeline_result) unless @schemas.fetch(kind).valid?(row)
        bytes = JSON.generate(row) + "\n"
        @total_bytes = @total_bytes.to_i + bytes.bytesize
        raise Failure.new(:build_resource_limit) if @total_bytes > PipelineProcess::LIMITS.fetch("totalBytes")
        @files.fetch(kind).write(bytes)
        @counts[kind] += 1
      end

      def write_file!(path, bytes)
        File.open(path, "wx", 0o600) { |file| file.write(bytes); file.fsync }
      end

      def prepare_media!(tree, files)
        @assets = {}
        captured = {}
        @records.fetch("media", []).sort_by { |row| row.fetch("id") }.each do |row|
          path = row.fetch("path")
          type = row.fetch("contentType")
          descriptor = captured.fetch([ path, type ]) do
            @store.capture!(tree: tree, entry: files.fetch(path), content_type: type).tap do |object|
              captured[[ path, type ]] = object
            end
          end
          key = row.fetch("assetKey")
          unless @assets.key?(key)
            @assets[key] = { "contentType" => type }
            emit("assets", { "asset_key" => key, "sha256" => descriptor.fetch("sha256"),
              "bytes" => descriptor.fetch("bytes"), "content_type" => type, "object_path" => descriptor.fetch("path") })
          end
          digest = descriptor.fetch("sha256")
          raise Failure.new(:invalid_media) if @objects.key?(digest) && @objects.fetch(digest) != descriptor
          @objects[digest] = descriptor
          @locales.each do |locale|
            emit("media", { "id" => row.fetch("id"), "entity_id" => row.fetch("entityId"), "asset_key" => key,
              "locale" => locale, "caption" => row.fetch("captions").fetch(locale), "alt" => row.fetch("alts").fetch(locale),
              "position" => row.fetch("position"), "is_primary" => row.fetch("primary") ? 1 : 0 })
          end
        rescue Failure => error
          raise Failure.new(error.code, location: error.location || { "file" => path })
        end
      end

      def prepare_documents!(tree, files)
        entities = SourceContract::ENTITY_KINDS.flat_map { |kind| @records.fetch(kind, []).map { |row| row.fetch("id") } }.to_set
        renderer = MarkdownDocument.new(entities: entities, assets: @assets)
        @records.fetch("section", []).sort_by { |row| row.fetch("id") }.each do |section|
          @locales.each do |locale|
            @check.call
            path = section.fetch("documents").fetch(locale)
            entry = files.fetch(path)
            unless File.extname(path) == ".md" && entry.fetch("bytes") <= MarkdownDocument::MAX_BYTES
              raise Failure.new(:invalid_document, location: { "file" => path })
            end
            bytes = tree.read(path, limit: MarkdownDocument::MAX_BYTES)
            unless bytes.bytesize == entry.fetch("bytes") && Digest::SHA256.hexdigest(bytes) == entry.fetch("sha256")
              raise Failure.new(:invalid_document, location: { "file" => path })
            end
            result = renderer.call(bytes)
            base = { "section_id" => section.fetch("id"), "locale" => locale }
            emit("documents", base.merge("markdown" => result.fetch(:markdown), "html" => result.fetch(:html)))
            result.fetch(:entity_ids).each { |id| emit("document_entities", base.merge("entity_id" => id)) }
            result.fetch(:asset_keys).each { |key| emit("document_assets", base.merge("asset_key" => key)) }
          rescue Failure => error
            raise Failure.new(error.code, location: error.location || { "file" => path })
          end
        end
      end

      def write_manifest!
        objects = @objects.sort.map(&:last)
        manifest = { "formatVersion" => 1, "objects" => objects }
        Contracts.validate!("media-manifest", manifest, code: :invalid_pipeline_result)
        bytes = JSON.generate(manifest)
        @media_descriptor = { "path" => "media.json", "sha256" => Digest::SHA256.hexdigest(bytes),
          "bytes" => bytes.bytesize, "objectCount" => objects.size, "totalBytes" => objects.sum { |object| object.fetch("bytes") } }
        write_file!(@stage.join("media.json"), bytes)
      end

      def verify_tables!(database, locale)
        KINDS.each do |kind|
          count = 0
          FileTree.open(@directory) do |tree|
            tree.each_line("#{kind}.jsonl", max_line_bytes: FileTree::JSON_LIMIT) do |line|
              @check.call
              row = Contracts.parse(line)
              next if row.key?("locale") && row.fetch("locale") != locale
              expected = row.except("locale")
              columns = expected.keys
              where = columns.map { |column| "\"#{column}\" = ?" }.join(" AND ")
              unless database.get_first_value("SELECT COUNT(*) FROM \"#{kind}\" WHERE #{where}", expected.values) == 1
                raise Failure.new(:invalid_pipeline_result)
              end
              count += 1
            end
          end
          unless count == database.get_first_value("SELECT COUNT(*) FROM \"#{kind}\"")
            raise Failure.new(:invalid_pipeline_result)
          end
        end
      end
  end
end
