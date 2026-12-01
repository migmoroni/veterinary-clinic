require "json"
require "digest"

class SourceFixture
  LOCALES = %w[pt-BR pt-PT gn-PY en-US es-ES fr-FR].freeze
  attr_reader :root, :records, :file_kinds, :digest

  def initialize(root)
    @root = Pathname.new(root)
    @file_kinds = {}
    @records = Hash.new { |hash, key| hash[key] = [] }
    seed
    write!
  end

  def labels(value)
    LOCALES.to_h { |locale| [ locale, value ] }
  end

  def write!
    records.each do |kind, rows|
      next if rows.empty?
      write("records/#{kind}.json", JSON.generate(rows), kind)
    end
    seal!
  end

  def write(path, bytes, kind)
    destination = root.join(path)
    FileUtils.mkdir_p(destination.dirname)
    File.binwrite(destination, bytes)
    file_kinds[path] = kind
  end

  def seal!
    files = file_kinds.sort.map do |path, kind|
      file = root.join(path)
      { path: path, kind: kind, bytes: file.size, sha256: Digest::SHA256.file(file).hexdigest }
    end
    bytes = JSON.generate(formatVersion: 1, locales: LOCALES, files: files)
    File.binwrite(root.join("source.json"), bytes)
    @digest = Digest::SHA256.hexdigest(bytes)
  end

  def manifest
    JSON.parse(File.read(root.join("source.json")))
  end

  private
    def seed
      entity_ids = %w[product manufacturer active_ingredient condition life protocol].to_h do |kind|
        [ kind, SecureRandom.uuid ]
      end
      %w[product manufacturer active_ingredient condition life].each do |kind|
        records["taxonomy"] << {
          "id" => "#{kind}-types", "domain" => kind, "purpose" => "type", "labels" => labels(kind)
        }
        records["term"] << {
          "id" => "#{kind}:root", "taxonomyId" => "#{kind}-types", "parentId" => nil,
          "position" => 0, "rank" => kind == "life" ? "domain" : nil,
          "maxSelections" => nil, "labels" => labels(kind)
        }
      end
      base = ->(kind) { { "id" => entity_ids.fetch(kind), "status" => "active" } }
      catalog = ->(kind) { base.call(kind).merge("typeTermId" => "#{kind}:root", "regionIds" => [ "br" ]) }
      records["product"] << catalog.call("product").merge(
        "manufacturerId" => entity_ids.fetch("manufacturer"),
        "activeIngredientIds" => [ entity_ids.fetch("active_ingredient") ],
        "lifeStages" => [ "adult" ], "treatmentKind" => "vaccine", "therapeuticSpectrum" => nil,
        "regulatoryIdentifiers" => %w[brazilMapa unitedStatesNada unitedStatesAnada gtinEan].to_h { |key| [ key, nil ] }
      )
      records["manufacturer"] << catalog.call("manufacturer").merge("website" => "https://example.test")
      records["active_ingredient"] << catalog.call("active_ingredient").merge(
        "scientificName" => nil, "casNumber" => nil, "atcVetCode" => nil, "denominationStandards" => []
      )
      records["condition"] << catalog.call("condition")
      records["life"] << base.call("life").merge(
        "taxonId" => "life:root", "originPlaceIds" => [ "br" ], "sizeTermId" => nil
      )
      metrics = %w[periodMin periodMax liveWeightKgMin liveWeightKgMax leanWeightKgMin leanWeightKgMax heightCmMin heightCmMax lengthCmMin lengthCmMax].to_h { |key| [ key, nil ] }
      records["life_metric"] << metrics.merge(
        "lifeId" => entity_ids.fetch("life"), "sex" => "male", "stage" => "adult",
        "periodUnit" => "months", "liveWeightKgMin" => 10, "liveWeightKgMax" => 20
      )
      records["place"] << {
        "id" => "br", "status" => "active", "placeType" => "country", "parentId" => nil,
        "countryCodes" => [ "BR" ], "latitude" => -15.0, "longitude" => -47.0
      }
      records["protocol"] << base.call("protocol").merge(
        "kind" => "vaccine", "productIds" => [ entity_ids.fetch("product") ],
        "doses" => [ { "id" => "first", "label" => labels("Primeira dose"), "validityValue" => 21, "validityUnit" => "days" } ]
      )
      entity_ids.merge("place" => "br").each do |kind, entity_id|
        LOCALES.each do |locale|
          records["translation"] << {
            "entityId" => entity_id, "locale" => locale, "name" => kind == "life" ? nil : kind,
            "aliases" => [], "summary" => nil
          }
        end
      end
      documents = LOCALES.to_h do |locale|
        path = "documents/about-#{locale}.md"
        write(path, "# Sobre\n\nDocumento de teste #{locale}.\n", "document")
        [ locale, path ]
      end
      records["section"] << {
        "id" => SecureRandom.uuid, "entityId" => entity_ids.fetch("product"), "key" => "about",
        "position" => 0, "titles" => labels("Sobre"), "documents" => documents
      }
      records["association"] << {
        "entityId" => entity_ids.fetch("product"), "relation" => "applicable_taxon", "termId" => "life:root", "position" => 0
      }
      write("assets/reference.pdf", "%PDF-1.4\nfixture\n%%EOF\n", "asset")
      records["media"] << {
        "id" => SecureRandom.uuid, "entityId" => entity_ids.fetch("product"), "path" => "assets/reference.pdf",
        "assetKey" => "reference", "contentType" => "application/pdf", "position" => 0,
        "primary" => true, "captions" => labels("Referência"), "alts" => labels("Documento de referência")
      }
    end
end
