require "digest"

module Knowledge
  class ValidatorContract
    BASE = "https://vet-knowledge.invalid/"
    LOCK = JSON.parse(Rails.root.join("pipeline/validator.lock.json").read, freeze: true).freeze
    LIMITS = JSON.parse(Rails.root.join("pipeline/validator-limits.json").read, freeze: true).freeze

    def initialize(package_root: Rails.root.join("pipeline/.venv/lib/python3.14/site-packages/vet_knowledge"))
      @documents = LOCK.fetch("validationResources").to_h do |entry|
        path = package_root.join(entry.fetch("path"))
        raise Failure.new(:validator_identity_mismatch) unless path.realpath == path.cleanpath
        bytes = File.binread(path)
        unless bytes.bytesize == entry.fetch("bytes") && Digest::SHA256.hexdigest(bytes) == entry.fetch("sha256")
          raise Failure.new(:validator_identity_mismatch)
        end
        uri = BASE + entry.fetch("path")
        [ uri, Contracts.parse(bytes).merge("$id" => uri) ]
      end
      @schemas = {}
      protocol = @documents.fetch(BASE + "contracts/validation/protocol.json")
      @exit_codes = protocol.fetch("exitCodes")
      %w[stdinBytes stdoutBytes stderrBytes].each do |limit|
        raise Failure.new(:validator_identity_mismatch) unless LIMITS.fetch(limit) == protocol.fetch("limits").fetch(limit)
      end
    rescue Errno::ENOENT, Errno::EACCES, Errno::ENOTDIR
      raise Failure.new(:validator_unavailable)
    end

    def identity
      LOCK.fetch("identity")
    end

    def profiles
      LOCK.fetch("profiles")
    end

    def validate_request!(value)
      validate!("request", value)
    end

    def resolve_reference(uri)
      @documents.fetch(uri.to_s)
    end

    def validate_response!(value, status)
      validate!("response", value)
      unless status.exited? && @exit_codes.fetch(value.fetch("status")) == status.exitstatus
        raise Failure.new(:invalid_validator_result)
      end
      case value.fetch("status")
      when "invocation_error" then raise Failure.new(:validator_invocation_failed)
      when "internal_error"
        code = { "installation.unavailable" => :validator_unavailable,
          "installation.mismatch" => :validator_identity_mismatch }.fetch(value.fetch("error").fetch("code"), :validator_failed)
        raise Failure.new(code)
      when "identity_mismatch" then raise Failure.new(:validator_identity_mismatch)
      end
      raise Failure.new(:validator_identity_mismatch) unless value.fetch("identity") == identity
      if value.fetch("status") == "described" && value.fetch("profiles").sort_by { |profile| profile.fetch("profile") } != profiles.sort_by { |profile| profile.fetch("profile") }
        raise Failure.new(:validator_identity_mismatch)
      end
      value
    end

    private
      def validate!(name, value)
        schema = @schemas[name] ||= JSONSchemer.schema(
          @documents.fetch(BASE + "contracts/validation/#{name}.schema.json"),
          regexp_resolver: "ecma", ref_resolver: ->(uri) { @documents.fetch(uri.to_s) })
        raise Failure.new(:invalid_validator_result) unless schema.valid?(value)
        value
      end
  end
end
