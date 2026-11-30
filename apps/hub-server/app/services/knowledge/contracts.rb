require "json"
require "json_schemer"

module Knowledge
  class Contracts
    def self.parse(bytes)
      text = bytes.dup.force_encoding(Encoding::UTF_8)
      raise Failure.new(:invalid_source) unless text.valid_encoding?
      JSON.parse(text, allow_duplicate_key: false, max_nesting: 64)
    rescue JSON::ParserError, ArgumentError
      raise Failure.new(:invalid_source)
    end

    DOCUMENTS = Dir[Rails.root.join("contracts/*.schema.json")].to_h do |path|
      [ File.basename(path, ".schema.json"), parse(File.binread(path)) ]
    end.freeze
    REFERENCES = DOCUMENTS.values.index_by { |document| document.fetch("$id") }.freeze

    def self.schema(name)
      @schemas ||= {}
      @schemas[name] ||= JSONSchemer.schema(DOCUMENTS.fetch(name),
        regexp_resolver: "ecma", ref_resolver: ->(uri) { REFERENCES.fetch(uri.to_s) })
    end

    def self.record_schema(kind)
      schema("authoring").ref("#/$defs/#{kind}")
    end

    def self.validate!(name, data, code: :invalid_source)
      raise Failure.new(code) unless schema(name).valid?(data)
      data
    end
  end
end
