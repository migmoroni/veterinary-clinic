module Knowledge
  class Build
    def initialize(run, process: PipelineProcess.new)
      @run = run
      @process = process
      hub = Rails.application.config.x.hub
      @root = hub.releases_root(Rails.env)
      @revision_root = hub.revisions_root(Rails.env).join(run.source_digest)
      @objects_root = hub.objects_root(Rails.env)
    end

    def call
      lock_path = @root.join(".build.lock")
      File.open(lock_path, File::RDWR | File::CREAT | File::NOFOLLOW, 0o600) do |lock|
        raise Failure.new(:unsafe_path) unless lock.stat.file?
        @deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + PipelineProcess::LIMITS.fetch("timeoutSeconds")
        until lock.flock(File::LOCK_EX | File::LOCK_NB)
          check!
          sleep 0.1
        end
        remove_stale_stages!
        revision = RevisionSnapshot.new(@run.requested_revision, root: @revision_root, check: method(:check!))
        manifest = revision.verify!
        contract = SourceContract.new(root: @revision_root, manifest: manifest, check: method(:check!))
        contract.validate!
        @stage = Pathname.new(Dir.mktmpdir(".build-#{@run.id}-", @root))
        editorial = EditorialProjection.new(root: @revision_root, manifest: manifest, records: contract.records,
          stage: @stage, objects_root: @objects_root, locales: @run.locales, check: method(:check!))
        editorial_digest = editorial.prepare!
        payload = {
          "protocolVersion" => 1, "releaseId" => @run.id, "sourceRevisionId" => @run.source_digest,
          "codeRevision" => @run.code_revision, "locales" => @run.locales,
          "revisionRoot" => @revision_root.to_s, "stagingRoot" => @stage.to_s,
          "parentPid" => Process.pid, "limits" => PipelineProcess::LIMITS, "editorialDigest" => editorial_digest
        }
        report = @process.call(payload) { check!; true }
        verify_report!(report)
        editorial.verify!(report)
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

      def check!
        now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        raise Failure.new(:build_timeout) if now >= @deadline
        if now >= @next_active_check.to_f
          raise Failure.new(:build_cancelled) unless active?
          @next_active_check = now + 0.25
        end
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
            Dir.children(@stage).sort == [ "media.json", ".editorial",
              *artifacts.map { |artifact| artifact.fetch("path") } ].sort
          raise Failure.new(:invalid_pipeline_result)
        end
        artifacts.each { |artifact| CatalogArtifact.verify!(@stage.join(artifact.fetch("path")), artifact, check: method(:check!)) }
      end

      def close!(report)
        raise Failure.new(:build_cancelled) unless active?
        unless Dir.children(@stage).sort == [ "media.json", *report.fetch("artifacts").map { |artifact| artifact.fetch("path") } ].sort
          raise Failure.new(:invalid_pipeline_result)
        end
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
