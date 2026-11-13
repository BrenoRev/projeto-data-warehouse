# Relatório Completo — Projeto de Integração de Dados (AV5)

**Disciplina:** CIn0137 — Banco de Dados (UFPE/CIn 2026.2)  
**Professora:** Valéria Cesário Times  
**Tema:** Febre de Chikungunya (SINAN 2024–2026)

---

## 1. Justificativa da Escolha da Base de Dados

As arboviroses urbanas representam um dos principais desafios de vigilância epidemiológica no Brasil. A **Febre de Chikungunya** (CID-10 `A92.0`), notificada compulsoriamente no **SINAN (Sistema de Informação de Agravos de Notificação)** e disponibilizada no OpenDataSUS, oferece um cenário realista de integração de dados públicos em larga escala:

1. **Anos consecutivos escolhidos (2024, 2025 e 2026):** optou-se pelos três anos mais recentes disponíveis no snapshot de **11/11/2026**, totalizando **821.428 notificações** (`CHIKBR24.csv`: 426.214; `CHIKBR25.csv`: 253.753; `CHIKBR26.csv`: 141.461, parcial até 31/10/2026 — SE 43).
2. **Heterogeneidade real das fontes:** embora os três CSVs compartilhem as mesmas 122 colunas, há divergências semânticas e operacionais entre sistemas (SINAN Online vs. e-SUS VS do Espírito Santo), entre o dicionário PDF e as tabelas `.cnv` do TabWin, além da necessidade de enriquecimento com fontes externas de formatos distintos (**Base Territorial DATASUS**, **IBGE SIDRA 6579** em JSON e **CNES**).
3. **Recorte nacional sem perda:** com ~821 mil linhas somadas, o volume completo do Brasil cabe na memória do Google Colab e no PostgreSQL local, dispensando recortes regionais que reduziriam a riqueza das análises.

---

## 2. Perfilamento e Diferenças Percebidas ao Longo do Tempo

O perfilamento completo executado em [00_perfilamento.py](../notebooks/00_perfilamento.py) e detalhado em [perfilamento_comparativo.md](perfilamento_comparativo.md) revelou:

- **Esquema:** 122 colunas idênticas nos 3 anos (o dicionário PDF documenta 121 campos, omitindo `NU_LOTE_I`).
- **Duplicatas exatas:** 186 em 2024, 105 em 2025 e 45 em 2026 (**336 linhas excedentes removidas**), restando **821.092 notificações**.
- **Divergência Espírito Santo (`TP_SISTEMA = 0`, e-SUS VS):** 22.983 registros em 2024, 6.029 em 2025 e 1.096 em 2026. O ES usa `A920` em vez de `A92.0` (em 2025–2026), preenche `0` onde o SINAN usa vazio e usa código CIR (5 dígitos) em `ID_REGIONA`. **Decisão:** manter e harmonizar o ES nas transformações, derivando Região de Saúde e Macrorregião pelo código do município (`tb_municip`).
- **Sorologia IgM em 2025:** `RES_CHIKS1`, `RES_CHIKS2` e `RESUL_PRNT` vieram vazios em 97,62% dos registros de 2025 (apenas o ES teve preenchimento), voltando a ser preenchidos em 2026.
- **Divergência Dicionário PDF vs. `.cnv`:** em `CLASSI_FIN`, o PDF lista `1/2/8`, mas os dados trazem `13 = Chikungunya`, `5 = Descartado` e `8 = Inconclusivo` (além de `0` do e-SUS VS). Prevalece a tabela autoritativa `Classchik.cnv`.
- **Anomalias de preenchimento:** `CS_ESCOL_N` mistura valores com e sem zero à esquerda (`05`, `06`, `07` vs. `5`, `6`, `7`); `NU_IDADE_N` apresentou 6 registros de 2 dígitos sem prefixo de unidade (`38, 35, 23` em 2024; `38, 11` em 2025; `43` em 2026); 46 registros têm `DT_ENCERRA < DT_NOTIFIC`.

---

## 3. Modelagem Dimensional (Esquema Estrela) e Dicionário de Dados

Seguindo a terminologia de **Elmasri & Navathe**, o Data Warehouse foi modelado em **Esquema Estrela (*Star Schema*)**:

- **Tabela Fato:** `fato_notificacao` (grão = 1 notificação única, 821.092 linhas).
- **Tabelas Dimensão:** `dim_tempo` (*role-playing* para notificação e sintomas), `dim_localidade` (*role-playing* para notificação e residência, enriquecida com DATASUS + IBGE SIDRA), `dim_paciente_perfil`, `dim_classificacao` e `dim_unidade` (enriquecida com CNES + `TipoUnidade.cnv`, incluindo membro `sk_unidade = 0` para unidades não identificadas).

A especificação completa de tipos, domínios, origens e regras de transformação está em [modelagem_e_dicionario.md](modelagem_e_dicionario.md), e os diagramas em [diagramas.drawio](diagramas.drawio).

---

## 4. Processos de Integração e Transformações Aplicadas

1. **Deduplicação exata:** 821.428 → **821.092** notificações (-336 linhas).
2. **Padronização temporal:** conversão para `DATE`; cálculo de `dias_sintoma_ate_notificacao` e `dias_notificacao_ate_encerramento` (convertendo 46 casos negativos em `NULL`); geração de Semana Epidemiológica pela regra MMWR.
3. **Decodificação de idade (`NU_IDADE_N`):** prefixos `1/2/3` → `0` anos; `4xxx` → `xxx`; 2 dígitos (6 casos) → valor direto em anos; agrupamento em 10 faixas etárias.
4. **Tradução e harmonização de domínios:** normalização de `A920` → `A92.0`, remoção de zeros à esquerda em `CS_ESCOL_N` (preservando `0 = Analfabeto`), preservação explícita de `"Ignorado/Branco"` para nulos e código `9`, e mapeamento conforme `.cnv`.
5. **Normalização de chaves externas:** `CO_MUNICIP` (6 dígitos) para DATASUS, `CO_MUNICDV` (7 dígitos) para IBGE SIDRA, `LPAD(..., 7, '0')` como `TEXT` para `ID_UNIDADE`/`CO_CNES`, substituição de vírgula decimal por ponto na Base Territorial e `"..."` por `NULL` no SIDRA.
6. **Geração de *surrogate keys*:** chaves inteiras sequenciais em todas as dimensões e resolução de FKs na `fato_notificacao`.

---

## 5. Comparativo entre ETL e ELT no Projeto

| Critério | Pipeline ETL (`dw_etl`) | Pipeline ELT (`dw_elt`) |
|---|---|---|
| **Onde transforma** | Em Python (`pandas`), fora do PostgreSQL | Dentro do PostgreSQL, via SQL (`/sql/elt/`) |
| **Carga no banco** | Carrega tabelas já limpas e modeladas (`COPY`) | Carrega dados crus em `stg_elt` (`TEXT` e `JSONB`) e transforma com `CTAS`, `JOIN`, `jsonb_array_elements` |
| **Vantagens observadas** | Facilidade para parsing de `.cnv` (LATIN1), limpeza de strings e validação passo a passo em memória | Rastreabilidade do dado bruto no banco, aproveitamento do otimizador SQL do PostgreSQL para `JOIN`s e agregações, zero gargalo de serialização intermediária |
| **Desvantagens observadas** | Maior consumo de RAM no Colab ao concatenar dataframes e fazer merges | SQL mais verboso para regras complexas (ex.: parser `.cnv` ainda exigiu pré-carga auxiliar) |
| **Adequação ao projeto** | Excelente para prototipação rápida e inspeção intermediária | Mais aderente a arquiteturas modernas de DW/Lakehouse e auditoria reproduzível via SQL versionado |

Ambos os pipelines produzem resultados equivalentes, validados pela consulta [00_auditoria_etl_vs_elt.sql](../sql/analises/00_auditoria_etl_vs_elt.sql).

---

## 6. Três Análises e Insights (Consultas SQL sobre a Estrela)

As consultas estão versionadas em `/sql/analises/` e são executadas com geração automática de gráficos no notebook [02_pipeline_elt_chikungunya.ipynb](../notebooks/elt/02_pipeline_elt_chikungunya.ipynb):

1. **Sazonalidade e Evolução Temporal ([01_sazonalidade_semanas_epi.sql](../sql/analises/01_sazonalidade_semanas_epi.sql)):**
   - *Pergunta:* Como evoluem as notificações e confirmações por semana epidemiológica entre 2024, 2025 e 2026 (no recorte comparável SE 01–43)?
   - *Aspecto metodológico:* O uso da SE 01–43 elimina o viés de 2026 ser parcial (até 31/10/2026), permitindo comparar o pico epidêmico do 1º semestre entre os três anos.
2. **Distribuição Geográfica e Incidência por 100 mil hab. ([02_incidencia_geografica_uf_regiao.sql](../sql/analises/02_incidencia_geografica_uf_regiao.sql)):**
   - *Pergunta:* Quais UFs/Regiões tiveram maior incidência confirmada por 100 mil habitantes e houve deslocamento geográfico entre 2024 e 2026?
   - *Aspecto metodológico:* Integra `fato_notificacao` + `dim_localidade` + população anual do IBGE SIDRA 6579.
3. **Perfil Demográfico, Gravidade e Critério Diagnóstico ([03_perfil_gravidade_criterio.sql](../sql/analises/03_perfil_gravidade_criterio.sql)):**
   - *Pergunta:* Como variam hospitalização e letalidade por faixa etária e sexo, e qual a proporção de confirmação laboratorial vs. clínico-epidemiológica?
   - *Nota metodológica:* Em 2025, a ausência de resultados IgM fora do ES impacta a proporção de confirmação laboratorial, evidenciando a importância do perfilamento prévio na interpretação dos indicadores.

---

## 7. Reflexão sobre o Aprendizado

- **Dados públicos reais exigem perfilamento antes de modelar:** confiar apenas no dicionário PDF levaria a erros graves em `CLASSI_FIN`, `CS_ESCOL_N` e `NU_IDADE_N`.
- **Diferença prática entre ETL e ELT:** implementar os mesmos requisitos em `pandas` e em `SQL` consolidou o entendimento de *staging*, *surrogate keys*, *role-playing dimensions* e processamento *in-database*.
- **Reprodutibilidade:** congelar o snapshot dos dados e versionar scripts SQL e notebooks para execução autônoma com PostgreSQL no Google Colab garante que o projeto possa ser auditado e reproduzido integralmente.
