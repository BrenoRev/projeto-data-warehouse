# Roteiro da Apresentação (Slides) — Projeto AV5

Estrutura concisa para os slides da apresentação, cobrindo todos os itens obrigatórios do enunciado:

1. **Capa:** Título do projeto, disciplina (CIn0137 — Banco de Dados, UFPE/CIn 2026.2), tema (Febre de Chikungunya — SINAN) e integrantes da equipe.
2. **A Base de Dados (Contexto, Fonte e Relevância):**
   - O que é o SINAN (OpenDataSUS) + fontes externas heterogêneas (Base Territorial DATASUS, IBGE SIDRA 4709 Censo 2022 + SIDRA 6579 2024–2025, CNES + tabelas `.cnv`).
   - Recorte: **2023, 2024 e 2025** (três anos epidemiológicos completos), totalizando **946.409 notificações brutas** (snapshot 11–12/11/2026).
3. **Diferenças Percebidas nos Dados ao Longo do Tempo (Perfilamento):**
   - Esquema constante (122 colunas, `NU_LOTE_I` ausente do PDF), mas mudanças operacionais importantes:
     - Espírito Santo (`e-SUS VS`): `TP_SISTEMA` vazio/`/` em 2023 vs. `0` em 2024–2025; `A920` em 2025; `CLASSI_FIN = 0` (385 em 2023); `ID_REGIONA` CIR vs. SINAN.
     - Ausência de sorologia IgM em 2025 fora do ES (`97,62%` vazio).
     - Divergência `CLASSI_FIN` (PDF 1/2/8 vs. dados reais 13/5/8), `CS_ESCOL_N` (`05`/`07` vs. `5`/`7`) e byte `0xad` LATIN1 no CNES.
4. **Tecnologias Utilizadas e Justificativa:**
   - Google Colab (ambiente reprodutível sem setup local), Python/`pandas` (ETL), PostgreSQL local no Colab (SGBD relacional robusto, suporte a `JSONB`, `COPY` e SQL analítico).
5. **Modelagem Dimensional (Esquema Estrela):**
   - Inserir imagem exportada da Página 1 de [diagramas.drawio](diagramas.drawio).
   - Destacar: grão (`fato_notificacao`), 5 dimensões (`dim_tempo`, `dim_localidade`, `dim_paciente_perfil`, `dim_classificacao`, `dim_unidade`) e *role-playing dimensions*.
6. **Fluxo de Integração e Comparação ETL vs. ELT:**
   - Inserir imagem exportada da Página 2 de [diagramas.drawio](diagramas.drawio).
   - Mostrar o que foi feito, por que foi feito e onde cada abordagem foi aplicada (`pandas` fora do banco vs. `stg_elt` + SQL `in-database`).
   - Evidência de resultados intermediários (946.409 → 946.004 após deduplicação; auditoria `dw_etl` = `dw_elt`).
7. **Três Análises e Insights (Gráficos do Colab):**
   - Slide 7A: Sazonalidade por Semana Epidemiológica (2023–2025 completos).
   - Slide 7B: Taxa de Incidência por 100 mil hab. por UF/Região.
   - Slide 7C: Gravidade por faixa etária/sexo e critério de confirmação.
8. **Papel de Cada Integrante e Lições Aprendidas:**
   - Tabela com contribuição e commits de cada membro + principais desafios superados.
