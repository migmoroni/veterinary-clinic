namespace :hub do
  namespace :source do
    desc "Sela tamanhos e hashes dos arquivos declarados, sem gerar catálogos"
    task seal: :environment do
      puts Knowledge::SourceManifest.new(root: Rails.application.config.x.hub.source_root).seal!
    rescue Knowledge::Failure => error
      warn JSON.generate("status" => "FAIL", "error" => error.as_json)
      abort "Fonte recusada."
    end

    desc "Audita a fonte canônica configurada sem capturar ou gerar catálogos"
    task audit: :environment do
      puts JSON.pretty_generate(Knowledge::SourceAudit.new(root: Rails.application.config.x.hub.source_root).call)
    rescue Knowledge::Failure => error
      warn JSON.generate("status" => "FAIL", "error" => error.as_json)
      abort "Fonte recusada."
    end
  end

  namespace :db do
    desc "Cria o schema canônico somente em um banco vazio"
    task init: :environment do
      ActiveRecord::Base.connection_pool.with_connection do |connection|
        connection.transaction do
          abort "hub:db:init exige um banco vazio; nenhuma tabela foi alterada." if connection.tables.any?

          ActiveRecord::Schema.verbose = false
          load Rails.root.join("db/schema.rb")
        end
      end
      puts "Schema operacional e Solid Queue criados."
    end
  end
end
