# Fase 01 — Updater Local Do Executável

## Invariantes E Contexto

Ler [README](README.md), configuração Tauri, capabilities e scripts de build.
Não alterar o catálogo ou exigir servidor Rails. Esta fase só começa quando o
trabalho de atualização do executável for solicitado.

## 1. Especificação

Definir plataformas suportadas, fluxo de confirmação do usuário, cancelamento,
canal e comportamento sem atualização. Conferir a documentação oficial do
updater na versão escolhida e declarar dependências antes de instalá-las.

## 2. Contrato/Schema

Usar o formato do plugin oficial para versão, plataforma, URL e assinatura.
Definir confiança de desenvolvimento e produção separadamente. Artefatos são
imutáveis; publicar um arquivo e promovê-lo para um canal são operações distintas.
Não criar um segundo protocolo genérico que exija adapter sem necessidade.

## 3. Teste

Cobrir versão superior, versão igual/inferior, plataforma ausente, assinatura
inválida, chave desconhecida, download interrompido e destino não permitido.
Preparar dois builds locais consecutivos para testar o fluxo completo.

## 4. Implementação Mínima

Integrar plugin, capabilities e interface. Servir manifest e artefatos em origem
HTTP local. Delegar verificação e instalação ao plugin; não criar updater próprio.

## 5. Quality Gate — Árbitro Cego

```sh
pnpm app-release:verify -- updater
git diff --check
```

O runner deve executar testes do consumidor real e retornar 0. O procedimento de
instalação dos dois builds complementa o gate, com evidência registrada; não
substitui testes automatizados. Executar depois
[$validate-workspace](../../../../.agents/skills/validate-workspace/SKILL.md) e
atualizar o state da iniciativa. Não declarar suporte a plataforma não verificada.
