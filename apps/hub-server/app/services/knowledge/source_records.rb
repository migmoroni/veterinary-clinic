module Knowledge
  class SourceRecords
    MAX_FILE_ROWS = 10_000
    MAX_ROWS = 1_000_000
    MAX_RECORD_BYTES = 128 * 1024

    def initialize(root:, manifest:)
      @root = root
      @entries = manifest.fetch("files").reject { |entry| %w[asset document].include?(entry.fetch("kind")) }
        .group_by { |entry| entry.fetch("kind") }
    end

    def kinds
      @entries.keys
    end

    def fetch(kind, _default = nil)
      Enumerator.new do |output|
        FileTree.open(@root) do |tree|
          @entries.fetch(kind, []).each do |entry|
            path = entry.fetch("path")
            rows = Contracts.parse(tree.read(path, limit: FileTree::JSON_LIMIT))
            unless rows.is_a?(Array) && rows.size.between?(1, MAX_FILE_ROWS)
              raise Failure.new(:invalid_source, location: { "file" => path })
            end
            rows.each_with_index do |row, position|
              @current = row
              @location = { "file" => path, "record" => position }
              if JSON.generate(row).bytesize > MAX_RECORD_BYTES
                raise Failure.new(:invalid_source, location: @location)
              end
              output << row
            end
          rescue Failure => error
            raise Failure.new(error.code, location: error.location || { "file" => path })
          end
        end
      ensure
        @current = @location = nil
      end
    end
    alias_method :[], :fetch

    def location(row)
      @location if row.equal?(@current)
    end
  end
end
