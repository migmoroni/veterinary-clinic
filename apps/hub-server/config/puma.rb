require_relative "environment"

threads 3, 3
bind "tcp://#{ENV.fetch("BINDING", "127.0.0.1")}:#{Integer(ENV.fetch("PORT", "3000"))}"
pidfile Rails.application.config.x.hub.state_root.join("tmp", Rails.env, "pids", "web.pid").to_s
