module Knowledge
  class CodeRevision
    def self.current
      revision = ENV["HUB_CODE_REVISION"]
      unless revision.is_a?(String) && /\A[0-9a-f]{40}\z/.match?(revision)
        raise Failure.new(:code_revision_unavailable)
      end
      revision
    end
  end
end
