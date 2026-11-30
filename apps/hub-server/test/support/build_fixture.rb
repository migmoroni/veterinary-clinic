require_relative "source_fixture"

class BuildFixture < SourceFixture
  def initialize(root)
    super
    records.delete("section")
    records.delete("media")
    file_kinds.delete_if do |path, kind|
      next false unless %w[section media document asset].include?(kind)
      File.unlink(self.root.join(path))
      true
    end
    product_id = records.fetch("product").first.fetch("id")
    records.fetch("translation").each do |row|
      next unless row.fetch("entityId") == product_id
      row["name"] = row.fetch("locale") == "pt-BR" ? "Ação veterinária 🐾" : "Veterinary care 🐾"
      row["aliases"] = [ "Ñandutí", "Straße" ]
      row["summary"] = "Texto com acentos e aỹ."
    end
    records.fetch("life_metric").first["liveWeightKgMin"] = 0.123456789012345
    records.fetch("place").first["latitude"] = -15.1234567890123
    write!
  end
end
