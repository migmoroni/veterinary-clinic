module Knowledge
  class Build
    def initialize(run, process: PipelineProcess.new)
      @run = run
      @process = process
      hub = Rails.application.config.x.hub
      @root = hub.releases_root(Rails.env)
      @revision_root = hub.revisions_root(Rails.env).join(run.source_digest)
    end

    def call
      lock_path = @root.join(".build.lock")
      File.open(lock_path, File::RDWR | File::CREAT | File::NOFOLLOW, 0o600) do |lock|
        raise Failure.new(:unsafe_path) unless lock.stat.file?
        deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + PipelineProcess::LIMITS.fetch("timeoutSeconds")
        until lock.flock(File::LOCK_EX | File::LOCK_NB)
          raise Failure.new(:build_cancelled) unless active?
          raise Failure.new(:build_timeout) if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
          sleep 0.1
        end
        remove_stale_stages!
        revision = RevisionSnapshot.new(@run.requested_revision, root: @revision_root)
        manifest = revision.verify!
        if manifest.fetch("files").any? { |entry| %w[section media document asset].include?(entry.fetch("kind")) }
          raise Failure.new(:unsupported_content)
        end
        @stage = Pathname.new(Dir.mktmpdir(".build-#{@run.id}-", @root))
        payload = {
          "protocolVersion" => 1, "releaseId" => @run.id, "sourceRevisionId" => @run.source_digest,
          "codeRevision" => @run.code_revision, "locales" => @run.locales,
          "revisionRoot" => @revision_root.to_s, "stagingRoot" => @stage.to_s,
          "parentPid" => Process.pid, "limits" => PipelineProcess::LIMITS
        }
        report = @process.call(payload) { active? }
        verify_report!(report)
        revision.verify!
        close!(report)
        report
      end
    rescue Errno::ENOSPC, Errno::EDQUOT, Errno::EFBIG
      raise Failure.new(:insufficient_storage)
    rescue Errno::ELOOP
      raise Failure.new(:unsafe_path)
    ensure
      FileUtils.remove_entry_secure(@stage) if @stage&.exist?
    end

    private
      def active?
        @run.reload.status == "running"
      end

      def remove_stale_stages!
        Dir.glob(@root.join(".build-*")).each do |path|
          next unless /\A\.build-[0-9a-f-]{36}-[A-Za-z0-9-]+\z/.match?(File.basename(path))
          FileUtils.remove_entry_secure(path)
        end
      end

      def verify_report!(report)
        Contracts.validate!("build-report", report, code: :invalid_pipeline_result)
        artifacts = report.fetch("artifacts")
        unless report.fetch("releaseId") == @run.id && report.fetch("sourceRevisionId") == @run.source_digest &&
            report.fetch("codeRevision") == @run.code_revision && report.fetch("locales") == @run.locales &&
            artifacts.map { |artifact| artifact.fetch("locale") } == @run.locales &&
            artifacts.all? { |artifact| artifact.fetch("path") == "#{artifact.fetch('locale')}.sqlite3" } &&
            Dir.children(@stage).sort == artifacts.map { |artifact| artifact.fetch("path") }.sort
          raise Failure.new(:invalid_pipeline_result)
        end
        artifacts.each { |artifact| CatalogArtifact.verify!(@stage.join(artifact.fetch("path")), artifact) }
      end

      def close!(report)
        raise Failure.new(:build_cancelled) unless active?
        File.open(@stage.join("report.json"), "wx", 0o600) do |file|
          file.write(JSON.generate(report))
          file.fsync
        end
        Dir.children(@stage).each do |name|
          File.open(@stage.join(name), File::RDONLY | File::NOFOLLOW) { |file| file.chmod(0o444); file.fsync }
        end
        File.chmod(0o555, @stage)
        File.open(@stage, File::RDONLY | File::NOFOLLOW, &:fsync)
        destination = @root.join(@run.id)
        raise Failure.new(:invalid_pipeline_result) if destination.exist? || destination.symlink?
        File.rename(@stage, destination)
        File.open(@root, File::RDONLY | File::NOFOLLOW, &:fsync)
      end
  end
end
