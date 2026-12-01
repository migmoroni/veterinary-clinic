require "test_helper"

class MarkdownDocumentTest < ActiveSupport::TestCase
  setup do
    @renderer = Knowledge::MarkdownDocument.new(entities: Set["owner"],
      assets: { "photo" => { "contentType" => "image/png" }, "reference" => { "contentType" => "application/pdf" } })
  end

  test "rendered content preserves Unicode formatting and typed references" do
    text = "# Ação 🐾\n\n~~aỹ~~ **ação**\n\n![Foto](asset:photo) [Anexo](asset:reference) [Entidade](entity:owner)\n\nhttps://example.test/path\n\n| A | B |\n|---|---|\n| 1 | 2 |\n"
    result = @renderer.call(text)
    assert_equal text, result.fetch(:markdown)
    assert_equal [ "owner" ], result.fetch(:entity_ids)
    assert_equal %w[photo reference], result.fetch(:asset_keys)
    html = result.fetch(:html)
    assert_includes html, "<h1>Ação 🐾</h1>"
    assert_includes html, '<img src="asset:photo" alt="Foto"'
    assert_includes html, '<a href="entity:owner">'
    assert_includes html, "<del>aỹ</del>"
    assert_includes html, "<table>"
    assert_not_includes html, "<input"
    assert_not_includes html, "style="
  end

  test "HTML active links remote images malformed text and absent references are errors" do
    cases = [ "<script>alert(1)</script>", "texto <b>HTML</b>", "<!-- comentário -->",
      "[X](javascript:alert)", "[X](jav&#x61;script:alert)", "[X](data:text/html,unsafe)",
      "[X](file:///tmp/private)", "[X](../private)", "[X](//example.test)",
      "[X](https://user:password@example.test)", "[X](https://example.test\\evil)",
      "![Remoto](https://example.test/a.png)", "![](asset:photo)", "![PDF](asset:reference)",
      "[X](entity:missing)", "[X](asset:missing)", "", " \n ", "a\x00b", "\xff".b,
      "x" * (1024 * 1024 + 1), "> " * 70 + "deep" ]
    cases.each do |markdown|
      error = assert_raises(Knowledge::Failure, markdown.byteslice(0, 50).inspect) { @renderer.call(markdown) }
      assert_equal "invalid_document", error.code
    end
  end

  test "code is escaped and parser defaults cannot activate raw HTML or highlighting" do
    result = @renderer.call("`<script>`\n\n```html\n<script>alert(1)</script>\n```\n")
    assert_includes result.fetch(:html), "&lt;script&gt;"
    assert_not_includes result.fetch(:html), "<script>"
    assert_not_includes result.fetch(:html), "style="
    assert_not_includes result.fetch(:html), '<a href="#'
  end
end
