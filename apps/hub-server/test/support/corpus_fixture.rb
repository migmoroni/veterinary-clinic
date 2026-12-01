require_relative "editorial_fixture"

class CorpusFixture < EditorialFixture
  def initialize(root)
    super
    product = records.fetch("product").first.fetch("id")
    %w[product manufacturer active_ingredient condition].each do |kind|
      identity = "#{kind}-classifications"
      records["taxonomy"] << { "id" => identity, "domain" => kind, "purpose" => "classification", "labels" => labels(kind) }
      records["term"] << { "id" => "#{kind}:class", "taxonomyId" => identity, "parentId" => nil,
        "position" => 0, "rank" => nil, "maxSelections" => 1, "labels" => labels("Classificação") }
      records["association"] << { "entityId" => records.fetch(kind).first.fetch("id"),
        "termId" => "#{kind}:class", "relation" => "classification", "position" => 0 }
    end
    [ [ "life", "size" ], [ "product", "target" ] ].each do |kind, purpose|
      records["taxonomy"] << { "id" => "#{kind}-#{purpose}", "domain" => kind, "purpose" => purpose, "labels" => labels(purpose) }
      records["term"] << { "id" => "#{kind}:#{purpose}", "taxonomyId" => "#{kind}-#{purpose}", "parentId" => nil,
        "position" => 0, "rank" => nil, "maxSelections" => nil, "labels" => labels(purpose) }
    end
    records.fetch("life").first["sizeTermId"] = "life:size"
    records["association"] << { "entityId" => product, "termId" => "product:target", "relation" => "target", "position" => 0 }
    records.fetch("active_ingredient").first.merge!("scientificName" => "Nome científico", "casNumber" => "123-45-6",
      "atcVetCode" => "QP", "denominationStandards" => %w[inn dcb])
    records.fetch("condition").first["status"] = "inactive"
    records.fetch("product").first["regulatoryIdentifiers"]["brazilMapa"] = "Registro de teste"
    metric = records.fetch("life_metric").first
    records["life_metric"] = %w[male female].product(%w[newborn young adult]).each_with_index.map do |(sex, stage), index|
      metric.merge("sex" => sex, "stage" => stage, "periodUnit" => %w[minutes hours days weeks months years][index],
        "lengthCmMin" => 10 + index, "lengthCmMax" => 20 + index)
    end
    write!
  end
end
