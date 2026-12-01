require "pathname"
require "fileutils"
require "active_support/security_utils"

module Hub
  class Configuration
    class Error < StandardError; end

    attr_reader :source_root, :state_root, :secret_key_base

    def initialize(env:, repository_root:)
      @operator_token = secret(env, "HUB_OPERATOR_TOKEN", /\A[0-9a-f]{64}\z/)
      @secret_key_base = secret(env, "SECRET_KEY_BASE", /\A[0-9a-f]{64,}\z/)
      @source_root = directory(env, "HUB_SOURCE_ROOT")
      @state_root = directory(env, "HUB_STATE_ROOT")
      repository = Pathname.new(repository_root).realpath

      if overlap?(source_root, state_root) ||
          overlap?(source_root, repository) || overlap?(state_root, repository)
        raise Error, "HUB_SOURCE_ROOT e HUB_STATE_ROOT devem ser externas ao repositório e disjuntas."
      end
      raise Error, "HUB_STATE_ROOT deve ser gravável." unless state_root.writable?
    end

    def authenticated?(authorization)
      expected = "Bearer #{@operator_token}"
      authorization.is_a?(String) &&
        ActiveSupport::SecurityUtils.secure_compare(authorization, expected)
    end

    def prepare_directories!(environment)
      unless %w[development test production].include?(environment.to_s)
        raise Error, "RAILS_ENV deve ser development, test ou production."
      end

      %W[db log tmp/#{environment}/cache tmp/#{environment}/pids revisions/#{environment} releases/#{environment} objects/#{environment}].each do |relative|
        current = state_root
        Pathname.new(relative).each_filename do |component|
          current = current.join(component)
          raise Error, "Diretórios operacionais não podem ser links simbólicos." if current.symlink?
          FileUtils.mkdir_p(current, mode: 0o700)
        end
      end

      %W[db/#{environment}.sqlite3 db/#{environment}.sqlite3-wal db/#{environment}.sqlite3-shm
        log/#{environment}.log tmp/#{environment}/pids/web.pid].each do |relative|
        raise Error, "Arquivos operacionais não podem ser links simbólicos." if state_root.join(relative).symlink?
      end
    end

    def inspect
      "#<Hub::Configuration>"
    end

    def revisions_root(environment)
      state_root.join("revisions", environment.to_s)
    end

    def releases_root(environment)
      state_root.join("releases", environment.to_s)
    end

    def objects_root(environment)
      state_root.join("objects", environment.to_s)
    end

    private
      def secret(env, name, pattern)
        value = env[name]
        raise Error, "#{name} ausente ou inválido." unless value.is_a?(String) && pattern.match?(value)
        value
      end

      def directory(env, name)
        value = env[name]
        raise Error, "#{name} deve ser um diretório absoluto, existente e legível." unless value.is_a?(String)

        path = Pathname.new(value)
        raise Error, "#{name} deve ser um diretório absoluto, existente e legível." unless path.absolute?

        path = path.realpath
        raise Error, "#{name} deve ser um diretório absoluto, existente e legível." unless path.directory? && path.readable?
        path
      rescue SystemCallError, ArgumentError
        raise Error, "#{name} deve ser um diretório absoluto, existente e legível."
      end

      def overlap?(left, right)
        left.ascend.any? { |path| path == right } || right.ascend.any? { |path| path == left }
      end
  end
end
