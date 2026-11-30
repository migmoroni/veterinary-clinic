module Knowledge
  class Failure < StandardError
    MESSAGES = {
      "invalid_source" => "O acervo não atende ao contrato de conhecimento.",
      "source_not_ready" => "A revisão solicitada não está integralmente disponível na fonte.",
      "source_changed" => "A fonte mudou durante a captura; publique uma revisão estável.",
      "source_unavailable" => "O diretório da fonte está indisponível.",
      "unsafe_path" => "A fonte ou o destino contém um caminho ou tipo de arquivo não permitido.",
      "insufficient_storage" => "Não há espaço disponível para fechar a revisão.",
      "capture_failed" => "Não foi possível concluir a captura.",
      "worker_interrupted" => "A fila registrou a interrupção do trabalho.",
      "code_revision_unavailable" => "HUB_CODE_REVISION deve identificar o commit do servidor.",
      "code_revision_mismatch" => "O worker executa outro commit; solicite uma nova captura.",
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
