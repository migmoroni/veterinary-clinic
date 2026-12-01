require "set"

module Knowledge
  class SourceContract
    ENTITY_KINDS = %w[product manufacturer active_ingredient condition life place protocol].freeze
    CATALOG_KINDS = %w[product manufacturer active_ingredient condition].freeze
    RANKS = %w[domain kingdom phylum class order family genus species breed variety].freeze
    VALIDITY_LIMITS = { "days" => 36600, "months" => 1200, "years" => 100 }.freeze
    attr_reader :records

    def initialize(root:, manifest:)
      @root = root
      @manifest = Contracts.validate!("source", manifest)
      @records = Hash.new { |hash, key| hash[key] = [] }
      @locations = {}
    end

    def validate!
      FileTree.open(@root) do |tree|
        @manifest.fetch("files").each do |entry|
          kind = entry.fetch("kind")
          next if %w[asset document].include?(kind)
          rows = Contracts.parse(tree.read(entry.fetch("path"), limit: FileTree::JSON_LIMIT))
          invalid! unless rows.is_a?(Array) && rows.any?
          validator = Contracts.record_schema(kind)
          rows.each_with_index { |row, position| @locations[row.object_id] = { "file" => entry.fetch("path"), "record" => position } }
          each_row(rows) { |row| invalid! unless validator.valid?(row) }
          @records[kind].concat(rows)
        rescue Failure => error
          raise Failure.new(error.code, location: error.location || { "file" => entry.fetch("path") })
        end
      end
      @by_kind = ENTITY_KINDS.to_h { |kind| [ kind, index(@records[kind]) ] }
      @entities = {}
      @entity_kinds = {}
      @by_kind.each do |kind, entries|
        each_row(entries.values) do |row|
          id = row.fetch("id")
          invalid! if @entities.key?(id)
          @entities[id] = row
          @entity_kinds[id] = kind
        end
      end
      invalid! if @entities.empty?
      @taxonomies = index(@records["taxonomy"])
      @terms = index(@records["term"])
      validate_trees!
      validate_entities!
      validate_translations!
      validate_editorial!
      validate_associations!
      validate_metrics!
      true
    end

    private
      def invalid!
        raise Failure.new(:invalid_source, location: @location)
      end

      def each_row(rows)
        rows.each do |row|
          previous = @location
          @location = @locations.fetch(row.object_id, previous)
          yield row
        ensure
          @location = previous
        end
      end

      def index(rows)
        unique!(rows) { |row| row.fetch("id") }
        rows.index_by { |row| row.fetch("id") }
      end

      def unique!(rows)
        keys = Set.new
        each_row(rows) { |row| invalid! unless keys.add?(yield(row)) }
      end

      def reference!(rows, id)
        rows.fetch(id) { invalid! }
      end

      def term!(id, domain:, purpose:)
        term = reference!(@terms, id)
        taxonomy = reference!(@taxonomies, term.fetch("taxonomyId"))
        invalid! unless taxonomy.fetch("domain") == domain && taxonomy.fetch("purpose") == purpose
        term
      end

      def validate_trees!
        unique!(@taxonomies.values) { |row| [ row.fetch("domain"), row.fetch("purpose") ] }
        unique!(@terms.values) { |row| row.values_at("taxonomyId", "parentId", "position") }
        each_row(@terms.values) do |term|
          taxonomy = reference!(@taxonomies, term.fetch("taxonomyId"))
          parent = term["parentId"] && reference!(@terms, term.fetch("parentId"))
          invalid! if parent && parent.fetch("taxonomyId") != term.fetch("taxonomyId")
          if taxonomy.values_at("domain", "purpose") == %w[life type]
            expected_rank = parent ? RANKS.index(parent.fetch("rank"))&.+(1) : 0
            invalid! unless expected_rank && expected_rank < RANKS.length && RANKS.index(term.fetch("rank")) == expected_rank
          else
            invalid! unless term.fetch("rank").nil?
          end
        end
        acyclic!(@terms)
        acyclic!(@by_kind.fetch("place"))
      end

      def acyclic!(rows)
        done = Set.new
        each_row(rows.values) do |row|
          id = row.fetch("id")
          trail = Set.new
          current = id
          while current && !done.include?(current)
            invalid! if trail.size >= 32 || !trail.add?(current)
            current = reference!(rows, current).fetch("parentId")
          end
          done.merge(trail)
        end
      end

      def validate_entities!
        CATALOG_KINDS.each do |kind|
          each_row(@by_kind.fetch(kind).values) do |row|
            term!(row.fetch("typeTermId"), domain: kind, purpose: "type")
            row.fetch("regionIds").each { |id| reference!(@by_kind.fetch("place"), id) }
          end
        end
        each_row(@by_kind.fetch("product").values) do |row|
          reference!(@by_kind.fetch("manufacturer"), row["manufacturerId"]) if row["manufacturerId"]
          row.fetch("activeIngredientIds").each { |id| reference!(@by_kind.fetch("active_ingredient"), id) }
        end
        unique!(@by_kind.fetch("life").values) { |row| row.fetch("taxonId") }
        each_row(@by_kind.fetch("life").values) do |row|
          term!(row.fetch("taxonId"), domain: "life", purpose: "type")
          term!(row["sizeTermId"], domain: "life", purpose: "size") if row["sizeTermId"]
          row.fetch("originPlaceIds").each { |id| reference!(@by_kind.fetch("place"), id) }
        end
        each_row(@by_kind.fetch("place").values) do |row|
          invalid! unless row.fetch("latitude").nil? == row.fetch("longitude").nil?
        end
        each_row(@by_kind.fetch("protocol").values) do |row|
          invalid! if row.fetch("productIds").empty?
          row.fetch("productIds").each do |id|
            product = reference!(@by_kind.fetch("product"), id)
            invalid! unless product.fetch("treatmentKind") == row.fetch("kind")
          end
          unique!(row.fetch("doses")) { |dose| dose.fetch("id") }
          row.fetch("doses").each do |dose|
            invalid! if dose.fetch("validityValue") > VALIDITY_LIMITS.fetch(dose.fetch("validityUnit"))
          end
        end
      end

      def validate_translations!
        translations = @records["translation"]
        unique!(translations) { |row| row.values_at("entityId", "locale") }
        each_row(translations) do |row|
          reference!(@entities, row.fetch("entityId"))
          life = @entity_kinds.fetch(row.fetch("entityId")) == "life"
          invalid! unless row.fetch("name").nil? == life
        end
        locales = translations.group_by { |row| row.fetch("entityId") }
        each_row(@entities.values) do |row|
          id = row.fetch("id")
          actual = locales.fetch(id, []).map { |row| row.fetch("locale") }.sort
          invalid! unless actual == @manifest.fetch("locales").sort
        end
      end

      def validate_editorial!
        files = @manifest.fetch("files").index_by { |entry| entry.fetch("path") }
        sections = @records["section"]
        media = @records["media"]
        index(sections)
        index(media)
        unique!(sections) { |row| row.values_at("entityId", "key") }
        [ sections, media ].each do |rows|
          unique!(rows) { |row| row.values_at("entityId", "position") }
          each_row(rows) { |row| reference!(@entities, row.fetch("entityId")) }
        end
        each_row(sections) do |row|
          row.fetch("documents").each_value do |path|
            invalid! unless reference!(files, path).fetch("kind") == "document"
          end
        end
        assets = {}
        each_row(media) do |row|
          invalid! unless reference!(files, row.fetch("path")).fetch("kind") == "asset"
          identity = row.values_at("path", "contentType")
          key = row.fetch("assetKey")
          invalid! if assets.key?(key) && assets.fetch(key) != identity
          assets[key] = identity
        end
        document_paths = sections.flat_map { |row| row.fetch("documents").values }.uniq.sort
        asset_paths = media.map { |row| row.fetch("path") }.uniq.sort
        invalid! unless document_paths == files.values.select { |entry| entry.fetch("kind") == "document" }.map { |entry| entry.fetch("path") }.sort
        invalid! unless asset_paths == files.values.select { |entry| entry.fetch("kind") == "asset" }.map { |entry| entry.fetch("path") }.sort
        unique!(media.select { |row| row.fetch("primary") }) { |row| row.fetch("entityId") }
      end

      def validate_associations!
        associations = @records["association"]
        unique!(associations) { |row| row.values_at("entityId", "relation", "termId") }
        unique!(associations) { |row| row.values_at("entityId", "relation", "position") }
        selections = Hash.new(0)
        each_row(associations) do |row|
          kind = @entity_kinds.fetch(row.fetch("entityId")) { invalid! }
          domain, purpose = case row.fetch("relation")
          when "classification"
            invalid! unless (CATALOG_KINDS + [ "life" ]).include?(kind)
            [ kind, "classification" ]
          when "applicable_taxon"
            invalid! unless %w[product protocol].include?(kind)
            [ "life", "type" ]
          when "target"
            invalid! unless kind == "product"
            [ "product", "target" ]
          end
          current = term!(row.fetch("termId"), domain: domain, purpose: purpose)
          while current
            key = [ row.fetch("entityId"), row.fetch("relation"), current.fetch("id") ]
            selections[key] += 1
            invalid! if current["maxSelections"] && selections[key] > current.fetch("maxSelections")
            current = current["parentId"] && @terms.fetch(current.fetch("parentId"))
          end
        end
      end

      def validate_metrics!
        unique!(@records["life_metric"]) { |row| row.values_at("lifeId", "sex", "stage") }
        each_row(@records["life_metric"]) do |row|
          reference!(@by_kind.fetch("life"), row.fetch("lifeId"))
          values = %w[period liveWeightKg leanWeightKg heightCm].flat_map do |prefix|
            minimum, maximum = row.values_at("#{prefix}Min", "#{prefix}Max")
            invalid! if minimum && maximum && minimum > maximum
            [ minimum, maximum ]
          end
          invalid! if values.compact.empty?
        end
      end
  end
end
