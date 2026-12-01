require "sqlite3"

module Knowledge
  class CatalogArtifact
    SCHEMA_QUERY = "SELECT type, name, tbl_name, sql FROM sqlite_schema ORDER BY type, name".freeze

    def self.verify!(path, descriptor, check: -> { })
      check.call
      File.open(path, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |file|
        unless file.stat.file? && file.size == descriptor.fetch("bytes") &&
            Digest::SHA256.file(file).hexdigest == descriptor.fetch("sha256")
          raise Failure.new(:invalid_pipeline_result)
        end
        SQLite3::Database.new("file:/proc/self/fd/#{file.fileno()}?mode=ro&immutable=1", uri: true, readonly: true) do |database|
          database.execute("PRAGMA trusted_schema = OFF")
          database.execute("PRAGMA query_only = ON")
          unless database.get_first_value("PRAGMA application_id") == 1447384139 &&
              database.get_first_value("PRAGMA user_version") == 1 && database.execute(SCHEMA_QUERY) == expected_schema &&
              database.execute("PRAGMA integrity_check") == [ [ "ok" ] ] && database.execute("PRAGMA foreign_key_check").empty? &&
              database.execute("SELECT singleton, schema_version, locale, content_digest FROM catalog_metadata") ==
                [ [ 1, 1, descriptor.fetch("locale"), descriptor.fetch("contentDigest") ] ] &&
              logical_digest(database, descriptor.fetch("locale"), check: check) == descriptor.fetch("contentDigest")
            raise Failure.new(:invalid_pipeline_result)
          end
        end
      end
    rescue SQLite3::Exception, SystemCallError
      raise Failure.new(:invalid_pipeline_result)
    end

    def self.expected_schema
      @expected_schema ||= begin
        database = SQLite3::Database.new(":memory:")
        database.execute_batch(File.read(Rails.root.join("contracts/catalog.sql")))
        database.execute(SCHEMA_QUERY)
      ensure
        database&.close
      end
    end

    def self.logical_digest(database, locale, check: -> { })
      digest = Digest::SHA256.new.update("catalog-logical-v1\n")
      digest.update(JSON.generate([ 1, locale ]) + "\n")
      tables = database.execute("SELECT name FROM sqlite_schema WHERE type='table' AND name<>'catalog_metadata' ORDER BY name").flatten
      tables.each do |table|
        info = database.execute("PRAGMA table_info(#{SQLite3::Database.quote(table)})")
        columns = info.map { |row| row[1] }
        primary = info.select { |row| row[5] > 0 }.sort_by { |row| row[5] }.map { |row| "\"#{row[1]}\"" }
        digest.update(JSON.generate([ table, columns ]) + "\n")
        database.execute("SELECT * FROM \"#{table}\" ORDER BY #{primary.join(', ')}") do |row|
          check.call
          cells = row.map { |cell| cell.is_a?(Float) ? { "f64" => [ cell ].pack("G").unpack1("H*") } : cell }
          digest.update(JSON.generate(cells) + "\n")
        end
      end
      digest.hexdigest
    end
  end
end
