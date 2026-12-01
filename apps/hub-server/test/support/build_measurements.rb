require "etc"

class BuildMeasurements
  def initialize(worker:, web:, state:)
    @worker = worker
    @web = web
    @state = state
    @page_size = Etc.sysconf(Etc::SC_PAGESIZE)
    @result = { "workerPeakRssBytes" => 0, "webPeakRssBytes" => 0, "pythonObserved" => false,
      "peakDiskBytes" => {}, "ioBytesByPid" => {} }
    @baseline = descendants(processes, @worker).to_h { |pid| [ pid.to_s, read_io(pid) || {} ] }
    @lock = Mutex.new
    @stop = false
    @thread = Thread.new do
      until @stop
        sample
        sleep 0.1
      end
    end
  end

  def result
    @lock.synchronize { Marshal.load(Marshal.dump(@result)) }
  end

  def stop
    @stop = true
    @thread.join
    result
  end

  private
    def processes
      Dir.glob("/proc/[0-9]*/stat").filter_map do |path|
        raw = File.read(path)
        values = raw.split(") ", 2).last.split
        [ File.basename(File.dirname(path)).to_i,
          { parent: values[1].to_i, rss: values[21].to_i * @page_size, python: raw.include?("(python") } ]
      rescue Errno::ENOENT, Errno::ESRCH, Errno::EACCES
        nil
      end.to_h
    end

    def descendants(entries, root)
      selected = [ root ]
      loop do
        added = entries.filter_map { |pid, item| pid if selected.include?(item.fetch(:parent)) && !selected.include?(pid) }
        break if added.empty?
        selected.concat(added)
      end
      selected
    end

    def sample
      entries = processes
      worker = descendants(entries, @worker)
      web = descendants(entries, @web)
      disk = disk_bytes if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= @next_disk.to_f
      @lock.synchronize do
        @result["workerPeakRssBytes"] = [ @result.fetch("workerPeakRssBytes"), worker.sum { |pid| entries.dig(pid, :rss).to_i } ].max
        @result["webPeakRssBytes"] = [ @result.fetch("webPeakRssBytes"), web.sum { |pid| entries.dig(pid, :rss).to_i } ].max
        @result["pythonObserved"] ||= worker.any? { |pid| entries.dig(pid, :python) }
        worker.each { |pid| sample_io(pid) }
        disk&.each { |key, bytes| @result.fetch("peakDiskBytes")[key] = [ @result.fetch("peakDiskBytes").fetch(key, 0), bytes ].max }
      end
    end

    def sample_io(pid)
      values = read_io(pid)
      return unless values
      baseline = @baseline.fetch(pid.to_s, {})
      @result.fetch("ioBytesByPid")[pid.to_s] = values.to_h { |key, value| [ key, value - baseline.fetch(key, 0) ] }
    end

    def read_io(pid)
      values = File.read("/proc/#{pid}/io").lines.to_h { |line| key, value = line.split(": "); [ key, value.to_i ] }
      values.slice("rchar", "wchar", "read_bytes", "write_bytes")
    rescue Errno::ENOENT, Errno::ESRCH, Errno::EACCES
      nil
    end

    def disk_bytes
      @next_disk = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 1
      result = Hash.new(0)
      Dir.glob(File.join(@state, "**/*"), File::FNM_DOTMATCH).each do |path|
        stat = File.lstat(path)
        next unless stat.file?
        relative = Pathname.new(path).relative_path_from(Pathname.new(@state)).to_s
        group = relative.start_with?("releases/") && relative.include?("/.build-") ? "staging" : relative.split("/").first
        result[group] += stat.blocks * 512
      rescue Errno::ENOENT
        next
      end
      result
    end
end
