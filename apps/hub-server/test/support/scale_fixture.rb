require_relative "build_fixture"

class ScaleFixture < BuildFixture
  DOCUMENT_BYTES = 1024**2
  SECTION_COUNT = 172
  ASSET_BYTES = 128 * 1024**2
  ASSET_COUNT = 8

  def initialize(root)
    super
    random = Random.new(501)
    owner = records.fetch("product").first.fetch("id")
    manufacturer = records.fetch("manufacturer").first.fetch("id")
    records["section"] = []
    SECTION_COUNT.times do |position|
      documents = LOCALES.to_h do |locale|
        path = "documents/#{position}/#{locale}.md"
        heading = "# Scale #{position} #{locale}\n\n"
        text = heading + random.bytes(DOCUMENT_BYTES / 2).unpack1("H*").byteslice(0, DOCUMENT_BYTES - heading.bytesize - 1) + "\n"
        write(path, text, "document")
        [ locale, path ]
      end
      records["section"] << { "id" => SecureRandom.uuid, "entityId" => owner, "key" => "section-#{position}",
        "position" => position, "titles" => labels("Section #{position}"), "documents" => documents }
    end
    records["media"] = []
    ASSET_COUNT.times do |position|
      path = "assets/#{position}.pdf"
      destination = self.root.join(path)
      destination.dirname.mkpath
      block = "% " + random.bytes(511).unpack1("H*") + "\n"
      chunk = block * 1024
      File.open(destination, "wb") do |file|
        file.write("%PDF-1.4\n% Synthetic throughput fixture #{position}\n")
        while file.pos < ASSET_BYTES - 6
          file.write(chunk.byteslice(0, [ chunk.bytesize, ASSET_BYTES - 6 - file.pos ].min))
        end
        file.write("%%EOF\n")
      end
      file_kinds[path] = "asset"
      [ owner, manufacturer ].each do |entity|
        records["media"] << { "id" => SecureRandom.uuid, "entityId" => entity, "assetKey" => "scale:#{position}",
          "path" => path, "contentType" => "application/pdf", "position" => position, "primary" => position.zero?,
          "captions" => labels("Shared synthetic PDF #{position}"), "alts" => labels("Synthetic PDF #{position}") }
      end
    end
    write!
  end
end
