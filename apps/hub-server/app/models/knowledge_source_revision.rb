class KnowledgeSourceRevision < ApplicationRecord
  serialize :locales, coder: JSON, type: Array
  attr_readonly :id, :format_version, :file_count, :total_bytes, :locales

  def descriptor
    {
      id: id, formatVersion: format_version, fileCount: file_count,
      totalBytes: total_bytes, locales: locales, createdAt: created_at.iso8601(6)
    }
  end
end
