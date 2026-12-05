module Knowledge
  class Failure < StandardError
    MESSAGES = {
      "validator_unavailable" => "O ambiente do validador está indisponível.",
      "validator_identity_mismatch" => "O validador instalado difere da entrega fixada.",
      "validator_invocation_failed" => "O pedido ao validador não atende ao protocolo.",
      "validator_failed" => "O validador registrou uma falha interna.",
      "invalid_validator_result" => "O validador não produziu um resultado íntegro conforme o protocolo.",
      "validator_timeout" => "O validador excedeu o tempo permitido.",
      "validator_cancelled" => "A validação foi interrompida.",
      "validator_resource_limit" => "O validador excedeu um limite de recursos.",
      "invalid_source" => "O acervo não atende ao contrato de conhecimento.",
      "source_not_ready" => "A revisão solicitada não está integralmente disponível na fonte.",
      "source_changed" => "A fonte mudou durante a captura; publique uma revisão estável.",
      "source_unavailable" => "O diretório da fonte está indisponível.",
      "unsafe_path" => "A fonte ou o destino contém um caminho ou tipo de arquivo não permitido.",
      "insufficient_storage" => "Não há espaço disponível para fechar a revisão.",
      "capture_failed" => "Não foi possível concluir a captura.",
      "worker_interrupted" => "A fila registrou a interrupção do trabalho.",
      "code_revision_unavailable" => "HUB_CODE_REVISION deve identificar o commit do servidor.",
      "code_revision_mismatch" => "O worker executa outro commit; solicite uma nova operação.",
      "invalid_document" => "O documento não atende ao perfil Markdown e às referências permitidas.",
      "invalid_media" => "A mídia não corresponde ao formato, tamanho ou checksum declarado.",
      "build_sql_error" => "A projeção ou a integridade do SQLite falhou.",
      "build_resource_limit" => "O build excedeu um limite de recursos.",
      "build_timeout" => "O build excedeu o tempo permitido.",
      "build_failed" => "Não foi possível concluir o processo de build.",
      "pipeline_unavailable" => "O ambiente Python do pipeline está indisponível.",
      "pipeline_version_mismatch" => "O ambiente do pipeline não corresponde às versões fixadas.",
      "invalid_pipeline_result" => "O processo não produziu um resultado íntegro conforme o contrato.",
      "build_cancelled" => "A execução do build foi interrompida.",
      "source_revision_not_found" => "Revisão validada não encontrada.",
      "release_not_found" => "Release não encontrada.",
      "unsupported_media_type" => "Content-Type deve ser application/json.",
      "request_too_large" => "O corpo da requisição excede 2 KiB.",
      "invalid_request" => "A requisição não atende ao contrato da operação.",
      "idempotency_conflict" => "A chave de idempotência pertence a outro payload."
    }.freeze

    attr_reader :code, :location

    def initialize(code, location: nil)
      @code = code.to_s
      @location = location
      super(MESSAGES.fetch(@code))
    end

    def as_json(*)
      result = { code: code, message: message }
      result[:location] = location if location
      result
    end
  end
end
