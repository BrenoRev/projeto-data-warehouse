# Relatório Completo — Projeto de Integração de Dados (AV5)

**Disciplina:** CIn0137 — Banco de Dados (UFPE/CIn 2026.2)  
**Professora:** Valéria Cesário Times  
**Tema:** Febre de Chikungunya (SINAN 2023–2025)

---

## 1. Justificativa da Escolha da Base de Dados

As arboviroses urbanas representam um dos principais desafios de vigilância epidemiológica no Brasil. A **Febre de Chikungunya** (CID-10 `A92.0`), notificada compulsoriamente no **SINAN (Sistema de Informação de Agravos de Notificação)** e disponibilizada no OpenDataSUS, oferece um cenário realista de integração de dados públicos em larga escala:

1. **Anos consecutivos escolhidos (2023, 2024 e 2025):** optou-se pelos três **anos epidemiológicos completos** mais recentes disponíveis no snapshot de **11–12/11/2026**, totalizando **946.409 notificações** (`CHIKBR23.csv`: 266.442; `CHIKBR24.csv`: 426.214; `CHIKBR25.csv`: 253.753). Evita-se assim o ano parcial de 2026, garantindo comparabilidade plena das 52/53 semanas epidemiológicas nos três anos (com ressalva apenas de encerramentos tardios ainda em curso em 2025).
2. **Heterogeneidade real das fontes:** embora os três CSVs compartilhem as mesmas 122 colunas, há divergências semânticas e operacionais entre sistemas (SINAN Online vs. e-SUS VS do Espírito Santo), entre o dicionário PDF e as tabelas `.cnv` do TabWin, além do enriquecimento com **Base Territorial DATASUS**, **IBGE SIDRA 4709 (Censo 2022) + SIDRA 6579 (Estimativas 2024–2025)** em JSON e **CNES** (LATIN1).
3. **Recorte nacional sem perda:** com ~946 mil linhas somadas, o volume completo do Brasil cabe na memória do Google Colab e no PostgreSQL local, dispensando recortes regionais.

---

## 2. Perfilamento e Diferenças Percebidas ao Longo do Tempo

O perfilamento completo executado em [00_perfilamento.py](../notebooks/00_perfilamento.py) e detalhado em [perfilamento_comparativo.md](perfilamento_comparativo.md) revelou:

- **Esquema:** 122 colunas idênticas nos 3 anos (o dicionário PDF documenta 121 campos, omitindo `NU_LOTE_I`).
- **Duplicatas exatas:** 114 em 2023, 186 em 2024 e 105 em 2025 (**405 linhas excedentes removidas**), restando **946.004 notificações**.
- **Divergência Espírito Santo (`e-SUS VS`):** 18.249 registros em 2023, 22.983 em 2024 e 6.029 em 2025. A identificação e preenchimento mudam entre os anos: em 2023 `TP_SISTEMA` vem vazio (e `/` em 6 registros) e há 385 registros com `CLASSI_FIN = 0`; em 2024 e 2025 `TP_SISTEMA = 0`; em 2025 usa `A920` em vez de `A92.0`; e nos três anos usa código CIR (5 dígitos) em `ID_REGIONA`. **Decisão:** manter e harmonizar o ES nas transformações, derivando Região de Saúde e Macrorregião pelo código do município (`tb_municip`).
- **Sorologia IgM em 2025:** `RES_CHIKS1`, `RES_CHIKS2` e `RESUL_PRNT` vieram vazios em 97,62% dos registros de 2025 (apenas o ES teve preenchimento), contrastando com 2023 e 2024.
- **Divergência Dicionário PDF vs. `.cnv`:** em `CLASSI_FIN`, o PDF lista `1/2/8`, mas os dados trazem `13 = Chikungunya`, `5 = Descartado` e `8 = Inconclusivo` (além de `0` do e-SUS VS). Prevalece a tabela autoritativa `Classchik.cnv`.
- **Anomalias de preenchimento e encoding:** `CS_ESCOL_N` mistura valores com e sem zero à esquerda (`05`, `07` vs. `5`, `7`); `NU_IDADE_N` apresentou 9 registros de 2 dígitos sem prefixo (4 em 2023, 3 em 2024, 2 em 2025); `CLINC_CHIK` trouxe `/` em 3 registros de 2023; 57 registros têm `DT_ENCERRA < DT_NOTIFIC`; e o novo recorte do CNES contém 1 byte `0xad` (LATIN1) na linha 1983.

---

## 3. Modelagem Dimensional (Esquema Estrela) e Dicionário de Dados

Seguindo a terminologia de **Elmasri & Navathe**, o Data Warehouse foi modelado em **Esquema Estrela (*Star Schema*)**:

- **Tabela Fato:** `fato_notificacao` (grão = 1 notificação única, 946.004 linhas).
- **Tabelas Dimensão:** `dim_tempo` (*role-playing* para notificação e sintomas), `dim_localidade` (*role-playing* para notificação e residência, enriquecida com DATASUS + IBGE SIDRA 4709/6579), `dim_paciente_perfil`, `dim_classificacao` e `dim_unidade` (enriquecida com CNES + `TipoUnidade.cnv`, incluindo membro `sk_unidade = 0` para unidades não identificadas).

A especificação completa está em [modelagem_e_dicionario.md](modelagem_e_dicionario.md) e os diagramas em [diagramas.drawio](diagramas.drawio).

---

## 4. Processos de Integração e Transformações Aplicadas

1. **Deduplicação exata:** 946.409 → **946.004** notificações (-405 linhas).
2. **Padronização temporal:** conversão para `DATE`; cálculo de `dias_sintoma_ate_notificacao` e `dias_notificacao_ate_encerramento` (convertendo 57 casos negativos em `NULL`); geração de Semana Epidemiológica pela regra MMWR.
3. **Decodificação de idade (`NU_IDADE_N`):** prefixos `1/2/3` → `0` anos; `4xxx` → `xxx`; 2 dígitos (9 casos) → valor direto em anos; agrupamento em 10 faixas etárias.
4. **Tradução e harmonização de domínios:** normalização de `A920` → `A92.0`, `TP_SISTEMA` vazio/`/` → `IGN`, remoção de zeros à esquerda em `CS_ESCOL_N` (preservando `0 = Analfabeto`), preservação explícita de `"Ignorado/Branco"` para nulos, `/` e código `9`.
5. **Normalização de chaves externas e população de 2023:** `CO_MUNICIP` (6 dígitos) para DATASUS, `CO_MUNICDV` (7 dígitos) para IBGE (**Censo 2022 / SIDRA 4709** como denominador oficial de 2023, pois o IBGE não publicou estimativa 6579 para 2023; **SIDRA 6579** para 2024 e 2025), leitura do CNES em `LATIN1`, `LPAD(..., 7, '0')` como `TEXT` para `ID_UNIDADE`/`CO_CNES`, substituição de vírgula decimal por ponto na Base Territorial e `"..."` por `NULL` no SIDRA.
6. **Geração de *surrogate keys*:** chaves inteiras sequenciais em todas as dimensões e resolução de FKs na `fato_notificacao`.

---

## 5. Comparativo entre ETL e ELT no Projeto

| Critério | Pipeline ETL (`dw_etl`) | Pipeline ELT (`dw_elt`) |
|---|---|---|
| **Onde transforma** | Em Python (`pandas`), fora do PostgreSQL | Dentro do PostgreSQL, via SQL (`/sql/elt/`) |
| **Carga no banco** | Carrega tabelas já limpas e modeladas (`COPY`) | Carrega dados crus em `stg_elt` (`TEXT` e `JSONB`) e transforma com `CTAS`, `JOIN`, `jsonb_array_elements` |
| **Vantagens observadas** | Facilidade para parsing de `.cnv` (LATIN1), limpeza de strings e validação passo a passo em memória | Rastreabilidade do dado bruto no banco, aproveitamento do otimizador SQL do PostgreSQL para `JOIN`s e agregações |
| **Desvantagens observadas** | Maior consumo de RAM no Colab ao concatenar dataframes e fazer merges | SQL mais verboso para regras complexas (ex.: parser `.cnv` exigiu pré-carga auxiliar) |
| **Adequação ao projeto** | Excelente para prototipação rápida e inspeção intermediária | Mais aderente a arquiteturas modernas de DW e auditoria reproduzível via SQL versionado |

Ambos os pipelines produzem resultados equivalentes, validados pela consulta [00_auditoria_etl_vs_elt.sql](../sql/analises/00_auditoria_etl_vs_elt.sql).

---

## 6. Três Análises e Insights (Consultas SQL sobre a Estrela)

As consultas estão versionadas em `/sql/analises/` e são executadas com geração automática de gráficos no notebook [02_pipeline_elt_chikungunya.ipynb](../notebooks/elt/02_pipeline_elt_chikungunya.ipynb):

1. **Sazonalidade e Evolução Temporal ([01_sazonalidade_semanas_epi.sql](../sql/analises/01_sazonalidade_semanas_epi.sql)):**
   - *Pergunta:* Como evoluem as notificações e confirmações por semana epidemiológica nos três anos completos (2023, 2024 e 2025)?
2. **Distribuição Geográfica e Incidência por 100 mil hab. ([02_incidencia_geografica_uf_regiao.sql](../sql/analises/02_incidencia_geografica_uf_regiao.sql)):**
   - *Pergunta:* Quais UFs/Regiões tiveram maior incidência confirmada por 100 mil habitantes e houve deslocamento geográfico entre 2023 e 2025?
3. **Perfil Demográfico, Gravidade e Critério Diagnóstico ([03_perfil_gravidade_criterio.sql](../sql/analises/03_perfil_gravidade_criterio.sql)):**
   - *Pergunta:* Como variam hospitalização e letalidade por faixa etária e sexo, e qual a proporção de confirmação laboratorial vs. clínico-epidemiológica? *(Com nota metodológica para a ausência de sorologia IgM fora do ES em 2025).*

---

## 7. Reflexão sobre o Aprendizado

- **Dados públicos reais exigem perfilamento contínuo:** a troca de 2026 para 2023 revelou novos desvios (`/` em `CLINC_CHIK` e `TP_SISTEMA`, byte `0xad` LATIN1 no CNES e ausência da série 6579 para 2023, resolvida com o Censo 2022 / SIDRA 4709).
- **Diferença prática entre ETL e ELT:** implementar as mesmas regras em `pandas` e em `SQL` consolidou o entendimento de *staging*, *surrogate keys*, *role-playing dimensions* e processamento *in-database*.
- **Reprodutibilidade:** congelar o snapshot dos dados e versionar scripts SQL e notebooks para execução autônoma com PostgreSQL no Google Colab garante auditabilidade completa.
