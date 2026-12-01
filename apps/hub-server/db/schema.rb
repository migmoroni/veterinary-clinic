# Schema canônico: operações de conhecimento e tabelas oficiais do Solid Queue 1.7.2.
# Carregar somente em banco vazio com bin/rails hub:db:init.
ActiveRecord::Schema[8.1].define do
  create_table "knowledge_source_revisions", id: false do |t|
    t.string "id", primary_key: true, null: false
    t.integer "format_version", null: false
    t.integer "file_count", null: false
    t.bigint "total_bytes", null: false
    t.text "locales", null: false
    t.timestamps null: false
    t.check_constraint "length(id) = 64 AND id NOT GLOB '*[^0-9a-f]*'", name: "source_revision_digest"
    t.check_constraint "format_version = 1 AND file_count BETWEEN 1 AND 100000 AND total_bytes BETWEEN 1 AND 68719476736", name: "source_revision_limits"
    t.check_constraint "json_valid(locales) AND json_type(locales) = 'array' AND json_array_length(locales) = 6", name: "source_revision_locales"
  end

  create_table "knowledge_releases", id: false do |t|
    t.string "id", primary_key: true, null: false
    t.string "source_revision_id", null: false
    t.string "code_revision", null: false
    t.text "locales", null: false
    t.text "report", null: false
    t.timestamps null: false
    t.index [ "id", "source_revision_id", "code_revision", "locales" ], unique: true, name: "knowledge_release_identity"
    t.index "source_revision_id"
    t.check_constraint "length(id) = 36 AND substr(id, 15, 1) = '4' AND substr(id, 20, 1) IN ('8', '9', 'a', 'b') AND length(replace(id, '-', '')) = 32 AND replace(id, '-', '') NOT GLOB '*[^0-9a-f]*' AND substr(id, 9, 1) = '-' AND substr(id, 14, 1) = '-' AND substr(id, 19, 1) = '-' AND substr(id, 24, 1) = '-'", name: "knowledge_release_id"
    t.check_constraint "length(code_revision) = 40 AND code_revision NOT GLOB '*[^0-9a-f]*'", name: "knowledge_release_code"
    t.check_constraint "json_valid(locales) AND json_type(locales) = 'array' AND json_array_length(locales) BETWEEN 1 AND 6", name: "knowledge_release_locales"
    t.check_constraint "json_valid(report) AND json_type(report) = 'object'", name: "knowledge_release_report"
  end
  add_foreign_key "knowledge_releases", "knowledge_source_revisions", column: "source_revision_id"

  create_table "knowledge_runs", id: false do |t|
    t.string "id", primary_key: true, null: false
    t.string "operation", null: false
    t.string "idempotency_key", null: false
    t.string "source_digest", null: false
    t.string "code_revision", null: false
    t.string "job_id", null: false
    t.string "status", null: false
    t.string "source_revision_id"
    t.string "requested_revision_id"
    t.string "release_id"
    t.text "locales", null: false, default: "[]"
    t.string "error_code"
    t.text "error_location"
    t.datetime "started_at"
    t.datetime "finished_at"
    t.timestamps null: false
    t.index [ "operation", "idempotency_key" ], unique: true
    t.index "job_id", unique: true
    t.index "source_revision_id"
    t.index "requested_revision_id"
    t.index "release_id", unique: true
    t.check_constraint <<~SQL.squish, name: "knowledge_run_operation"
      json_valid(locales) AND json_type(locales) = 'array' AND
      ((operation = 'source_capture' AND requested_revision_id IS NULL AND json_array_length(locales) = 0 AND release_id IS NULL) OR
       (operation = 'build' AND requested_revision_id IS NOT NULL AND requested_revision_id = source_digest AND json_array_length(locales) BETWEEN 1 AND 6))
    SQL
    %w[id idempotency_key job_id].each do |column|
      t.check_constraint <<~SQL.squish, name: "knowledge_run_#{column}"
        length(#{column}) = 36 AND
        substr(#{column}, 9, 1) = '-' AND substr(#{column}, 14, 1) = '-' AND
        substr(#{column}, 19, 1) = '-' AND substr(#{column}, 24, 1) = '-' AND
        length(replace(#{column}, '-', '')) = 32 AND replace(#{column}, '-', '') NOT GLOB '*[^0-9a-f]*' AND
        substr(#{column}, 15, 1) = '4' AND substr(#{column}, 20, 1) IN ('8', '9', 'a', 'b')
      SQL
    end
    t.check_constraint "length(source_digest) = 64 AND source_digest NOT GLOB '*[^0-9a-f]*'", name: "knowledge_run_digest"
    t.check_constraint "length(code_revision) = 40 AND code_revision NOT GLOB '*[^0-9a-f]*'", name: "knowledge_run_code_revision"
    t.check_constraint "error_code IS NULL OR error_code IN ('invalid_source', 'source_not_ready', 'source_changed', 'source_unavailable', 'unsafe_path', 'insufficient_storage', 'capture_failed', 'worker_interrupted', 'code_revision_unavailable', 'code_revision_mismatch', 'invalid_document', 'invalid_media', 'build_sql_error', 'build_resource_limit', 'build_timeout', 'build_failed', 'pipeline_unavailable', 'pipeline_version_mismatch', 'invalid_pipeline_result', 'build_cancelled')", name: "knowledge_run_error"
    t.check_constraint "error_location IS NULL OR (error_code IS NOT NULL AND json_valid(error_location) AND json_type(error_location) = 'object')", name: "knowledge_run_error_location"
    t.check_constraint <<~SQL.squish, name: "knowledge_run_state"
      (status = 'queued' AND started_at IS NULL AND finished_at IS NULL AND source_revision_id IS NULL AND error_code IS NULL) OR
      (status = 'running' AND started_at IS NOT NULL AND finished_at IS NULL AND source_revision_id IS NULL AND error_code IS NULL) OR
      (status = 'succeeded' AND started_at IS NOT NULL AND finished_at IS NOT NULL AND source_revision_id IS NOT NULL AND source_revision_id = source_digest AND error_code IS NULL) OR
      (status = 'failed' AND finished_at IS NOT NULL AND source_revision_id IS NULL AND error_code IS NOT NULL)
    SQL
    t.check_constraint "(status = 'succeeded' AND operation = 'build' AND release_id IS NOT NULL AND release_id = id) OR (release_id IS NULL AND (status <> 'succeeded' OR operation = 'source_capture'))", name: "knowledge_run_release"
  end
  add_foreign_key "knowledge_runs", "knowledge_source_revisions", column: "source_revision_id"
  add_foreign_key "knowledge_runs", "knowledge_source_revisions", column: "requested_revision_id"
  add_foreign_key "knowledge_runs", "knowledge_releases",
    column: %w[release_id source_digest code_revision locales],
    primary_key: %w[id source_revision_id code_revision locales]

  create_table "solid_queue_blocked_executions" do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.string "concurrency_key", null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.index [ "concurrency_key", "priority", "job_id" ], name: "index_solid_queue_blocked_executions_for_release"
    t.index [ "expires_at", "concurrency_key" ], name: "index_solid_queue_blocked_executions_for_maintenance"
    t.index [ "job_id" ], name: "index_solid_queue_blocked_executions_on_job_id", unique: true
  end

  create_table "solid_queue_claimed_executions" do |t|
    t.bigint "job_id", null: false
    t.bigint "process_id"
    t.datetime "created_at", null: false
    t.index [ "job_id" ], name: "index_solid_queue_claimed_executions_on_job_id", unique: true
    t.index [ "process_id", "job_id" ], name: "index_solid_queue_claimed_executions_on_process_id_and_job_id"
  end

  create_table "solid_queue_failed_executions" do |t|
    t.bigint "job_id", null: false
    t.text "error"
    t.datetime "created_at", null: false
    t.index [ "job_id" ], name: "index_solid_queue_failed_executions_on_job_id", unique: true
  end

  create_table "solid_queue_jobs" do |t|
    t.string "queue_name", null: false
    t.string "class_name", null: false
    t.text "arguments"
    t.integer "priority", default: 0, null: false
    t.string "active_job_id"
    t.datetime "scheduled_at"
    t.datetime "finished_at"
    t.string "concurrency_key"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "batch_id"
    t.index [ "active_job_id" ], name: "index_solid_queue_jobs_on_active_job_id"
    t.index [ "batch_id" ], name: "index_solid_queue_jobs_on_batch_id"
    t.index [ "class_name" ], name: "index_solid_queue_jobs_on_class_name"
    t.index [ "finished_at" ], name: "index_solid_queue_jobs_on_finished_at"
    t.index [ "queue_name", "finished_at" ], name: "index_solid_queue_jobs_for_filtering"
    t.index [ "scheduled_at", "finished_at" ], name: "index_solid_queue_jobs_for_alerting"
  end

  create_table "solid_queue_pauses" do |t|
    t.string "queue_name", null: false
    t.datetime "created_at", null: false
    t.index [ "queue_name" ], name: "index_solid_queue_pauses_on_queue_name", unique: true
  end

  create_table "solid_queue_processes" do |t|
    t.string "kind", null: false
    t.datetime "last_heartbeat_at", null: false
    t.bigint "supervisor_id"
    t.integer "pid", null: false
    t.string "hostname"
    t.text "metadata"
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.index [ "last_heartbeat_at" ], name: "index_solid_queue_processes_on_last_heartbeat_at"
    t.index [ "name", "supervisor_id" ], name: "index_solid_queue_processes_on_name_and_supervisor_id", unique: true
    t.index [ "supervisor_id" ], name: "index_solid_queue_processes_on_supervisor_id"
  end

  create_table "solid_queue_ready_executions" do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.datetime "created_at", null: false
    t.index [ "job_id" ], name: "index_solid_queue_ready_executions_on_job_id", unique: true
    t.index [ "priority", "job_id" ], name: "index_solid_queue_poll_all"
    t.index [ "queue_name", "priority", "job_id" ], name: "index_solid_queue_poll_by_queue"
  end

  create_table "solid_queue_recurring_executions" do |t|
    t.bigint "job_id", null: false
    t.string "task_key", null: false
    t.datetime "run_at", null: false
    t.datetime "created_at", null: false
    t.index [ "job_id" ], name: "index_solid_queue_recurring_executions_on_job_id", unique: true
    t.index [ "task_key", "run_at" ], name: "index_solid_queue_recurring_executions_on_task_key_and_run_at", unique: true
  end

  create_table "solid_queue_recurring_tasks" do |t|
    t.string "key", null: false
    t.string "schedule", null: false
    t.string "command", limit: 2048
    t.string "class_name"
    t.text "arguments"
    t.string "queue_name"
    t.integer "priority", default: 0
    t.boolean "static", default: true, null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index [ "key" ], name: "index_solid_queue_recurring_tasks_on_key", unique: true
    t.index [ "static" ], name: "index_solid_queue_recurring_tasks_on_static"
  end

  create_table "solid_queue_scheduled_executions" do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.datetime "scheduled_at", null: false
    t.datetime "created_at", null: false
    t.index [ "job_id" ], name: "index_solid_queue_scheduled_executions_on_job_id", unique: true
    t.index [ "scheduled_at", "priority", "job_id" ], name: "index_solid_queue_dispatch_all"
  end

  create_table "solid_queue_semaphores" do |t|
    t.string "key", null: false
    t.integer "value", default: 1, null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index [ "expires_at" ], name: "index_solid_queue_semaphores_on_expires_at"
    t.index [ "key", "value" ], name: "index_solid_queue_semaphores_on_key_and_value"
    t.index [ "key" ], name: "index_solid_queue_semaphores_on_key", unique: true
  end

  create_table "solid_queue_batches" do |t|
    t.string "active_job_batch_id"
    t.string "description"
    t.text "on_finish"
    t.text "on_success"
    t.text "on_failure"
    t.text "metadata"
    t.integer "total_jobs", default: 0, null: false
    t.integer "completed_jobs", default: 0, null: false
    t.integer "failed_jobs", default: 0, null: false
    t.datetime "enqueued_at"
    t.datetime "finished_at"
    t.datetime "failed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index [ "active_job_batch_id" ], name: "index_solid_queue_batches_on_active_job_batch_id", unique: true
    t.index [ "finished_at" ], name: "index_solid_queue_batches_on_finished_at"
  end

  create_table "solid_queue_batch_executions" do |t|
    t.bigint "job_id", null: false
    t.bigint "batch_id", null: false
    t.datetime "created_at", null: false
    t.index [ "job_id" ], name: "index_solid_queue_batch_executions_on_job_id", unique: true
    t.index [ "batch_id" ], name: "index_solid_queue_batch_executions_on_batch_id"
  end

  add_foreign_key "solid_queue_batch_executions", "solid_queue_batches", column: "batch_id", on_delete: :cascade
  add_foreign_key "solid_queue_batch_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_blocked_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_claimed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_failed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_ready_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_recurring_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_scheduled_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
end
