namespace :hub do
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
