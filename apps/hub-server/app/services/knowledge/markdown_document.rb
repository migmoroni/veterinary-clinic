require "commonmarker"
require "set"
require "uri"

module Knowledge
  class MarkdownDocument
    MAX_BYTES = 1024 * 1024
    OPTIONS = {
      parse: { max_nesting_depth: 64, smart: false },
      render: { unsafe: false, hardbreaks: false, escaped_char_spans: false },
      extension: { table: true, strikethrough: true, autolink: true, tasklist: false,
        shortcodes: false, header_ids: nil, front_matter_delimiter: nil }
    }.freeze
    PLUGINS = { syntax_highlighter: nil }.freeze

    def initialize(entities:, assets:)
      @entities = entities
      @assets = assets
    end

    def call(bytes)
      markdown = bytes.dup.force_encoding(Encoding::UTF_8)
      unless markdown.valid_encoding? && markdown.bytesize <= MAX_BYTES &&
          !markdown.include?("\x00") && !markdown.strip.empty?
        raise Failure.new(:invalid_document)
      end
      document = Commonmarker.parse(markdown, options: OPTIONS)
      entities = Set.new
      assets = Set.new
      document.walk do |node|
        raise Failure.new(:invalid_document) if %i[html_inline html_block raw].include?(node.type)
        next unless %i[link image].include?(node.type)
        url = node.url
        if url.start_with?("entity:") && node.type == :link && @entities.include?(url.delete_prefix("entity:"))
          entities.add(url.delete_prefix("entity:"))
        elsif url.start_with?("asset:") && (asset = @assets[url.delete_prefix("asset:")])
          if node.type == :image
            alternative = []
            node.walk { |child| alternative << child.string_content if %i[text code].include?(child.type) }
            raise Failure.new(:invalid_document) unless asset.fetch("contentType").start_with?("image/") &&
              !alternative.join.strip.empty?
          end
          assets.add(url.delete_prefix("asset:"))
        elsif node.type != :link || !https?(url)
          raise Failure.new(:invalid_document)
        end
      end
      html = document.to_html(options: OPTIONS, plugins: PLUGINS)
      raise Failure.new(:invalid_document) if html.strip.empty? || html.bytesize > MAX_BYTES * 4
      { markdown: markdown, html: html, entity_ids: entities.to_a.sort, asset_keys: assets.to_a.sort }
    rescue Commonmarker::NestingDepthExceededError, URI::InvalidURIError
      raise Failure.new(:invalid_document)
    end

    private
      def https?(url)
        return false if /[\x00-\x20\x7f\\]/.match?(url)
        uri = URI.parse(url)
        uri.is_a?(URI::HTTPS) && uri.host.present? && uri.userinfo.nil? && uri.port.between?(1, 65535)
      end
  end
end
