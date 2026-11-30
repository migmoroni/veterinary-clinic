class KnowledgeRelease < ApplicationRecord
  belongs_to :source_revision, class_name: "KnowledgeSourceRevision"
  serialize :locales, coder: JSON, type: Array
  serialize :report, coder: JSON, type: Hash

  def readonly?
    persisted?
  end

  def artifacts
    report.fetch("artifacts")
  end

  def descriptor
    report.except("protocolVersion", "releaseId").merge(
      "id" => id, "status" => "validated", "createdAt" => created_at.iso8601(6))
  end
end
