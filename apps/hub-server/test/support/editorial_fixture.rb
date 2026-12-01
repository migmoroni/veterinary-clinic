require "zlib"
require_relative "source_fixture"

class EditorialFixture < SourceFixture
  def initialize(root)
    super
    write("assets/photo.png", self.class.png, "asset")
    product = records.fetch("product").first.fetch("id")
    manufacturer = records.fetch("manufacturer").first.fetch("id")
    [ [ product, "photo", 1 ], [ manufacturer, "photo", 0 ], [ product, "photo:copy", 2 ] ].each do |owner, key, position|
      records["media"] << { "id" => SecureRandom.uuid, "entityId" => owner, "assetKey" => key,
        "path" => "assets/photo.png", "contentType" => "image/png", "position" => position, "primary" => false,
        "captions" => LOCALES.to_h { |locale| [ locale, "Legenda #{locale}" ] },
        "alts" => LOCALES.to_h { |locale| [ locale, "Alternativa #{locale}" ] } }
    end
    records.fetch("section").first.fetch("documents").each do |locale, path|
      write(path, "# Sobre #{locale}\n\n**Conhecimento 🐾** aỹ.\n\n![Alternativa #{locale}](asset:photo)\n\n[Fabricante](entity:#{manufacturer}) [Referência](asset:reference) [Site](https://example.test/ref)\n\n| A | B |\n|---|---|\n| um | dois |\n", "document")
      records.fetch("section").first.fetch("titles")[locale] = "Sobre #{locale}"
    end
    write!
  end

  def self.png(color = 42)
    chunk = lambda do |kind, data|
      [ data.bytesize ].pack("N") + kind + data + [ Zlib.crc32(kind + data) ].pack("N")
    end
    "\x89PNG\r\n\x1a\n".b + chunk.call("IHDR", [ 1, 1, 8, 2, 0, 0, 0 ].pack("NNCCCCC")) +
      chunk.call("IDAT", Zlib::Deflate.deflate([ 0, color, color, color ].pack("C*"))) + chunk.call("IEND", "".b)
  end
end
