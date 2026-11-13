# Data Warehouse Febre de Chikungunya (SINAN 2024–2026) — CIn0137 Banco de Dados (UFPE/CIn 2026.2)

Projeto de Integração de Dados (AV5) que integra **três anos consecutivos de notificações de Febre de Chikungunya do SINAN (2024, 2025 e 2026)** com fontes externas heterogêneas (**Base Territorial DATASUS**, **IBGE SIDRA 6579**, **CNES** e tabelas **TabWin `.cnv`**) em um **Data Warehouse modelado em Esquema Estrela** no **PostgreSQL**, implementado em **dois pipelines paralelos no Google Colab**: **ETL** e **ELT**.

## Estrutura do Repositório

```text
├── dados/
│   ├── README.md                      # Documentação das fontes principais e snapshot (11/11/2026)
│   ├── sinan_chikungunya/             # CHIKBR24.csv.zip, CHIKBR25.csv.zip, CHIKBR26.csv.zip e dicionário PDF
│   └── externos/                      # Base Territorial DATASUS, IBGE SIDRA (JSON), CNES e TabWin (.cnv/.dbf)
├── docs/
│   ├── perfilamento_comparativo.md    # Comparação detalhada entre 2024, 2025 e 2026
│   ├── modelagem_e_dicionario.md      # Esquema Estrela, regras de transformação e dicionário de dados
│   ├── diagramas.drawio               # Diagramas (Esquema Estrela + Fluxo ETL vs. ELT)
│   ├── relatorio.md                   # Relatório completo do projeto
│   └── apresentacao.md                # Roteiro dos slides da apresentação
├── notebooks/
│   ├── 00_perfilamento.py             # Script de perfilamento exploratório sobre os CSVs brutos
│   ├── etl/
│   │   └── 01_pipeline_etl_chikungunya.ipynb   # Notebook 1: Pipeline ETL (pandas -> PostgreSQL dw_etl)
│   └── elt/
│       └── 02_pipeline_elt_chikungunya.ipynb   # Notebook 2: Pipeline ELT (staging -> SQL dw_elt + Análises)
└── sql/
    ├── elt/
    │   ├── 01_criar_schemas_e_staging.sql      # Criação de stg_elt e dw_elt
    │   ├── 02_transformar_dimensoes.sql        # Transformações das 5 dimensões em SQL
    │   └── 03_transformar_fato.sql             # Construção da fato_notificacao em SQL
    └── analises/
        ├── 00_auditoria_etl_vs_elt.sql         # Conferência de equivalência dw_etl vs. dw_elt
        ├── 01_sazonalidade_semanas_epi.sql     # Análise 1: Sazonalidade (MMWR)
        ├── 02_incidencia_geografica_uf_regiao.sql # Análise 2: Incidência por 100 mil hab.
        └── 03_perfil_gravidade_criterio.sql    # Análise 3: Gravidade e critério diagnóstico
```

## Como Executar no Google Colab (Passo a Passo)

Os dois notebooks são autossuficientes: instalam e iniciam o **PostgreSQL localmente na VM do Colab**, descompactam os `.csv.zip` de `dados/sinan_chikungunya/` e executam todo o pipeline.

1. Atualize a variável `REPO_URL` na primeira célula de código dos notebooks com a URL pública deste repositório no GitHub (ou faça upload da pasta do projeto no Colab).
2. Abra e execute **`notebooks/etl/01_pipeline_etl_chikungunya.ipynb`** no Google Colab para rodar o pipeline **ETL** (popula o schema `dw_etl`).
3. Na mesma sessão (ou em uma nova), abra e execute **`notebooks/elt/02_pipeline_elt_chikungunya.ipynb`** para rodar o pipeline **ELT** (popula `stg_elt` e `dw_elt`), executar a auditoria `dw_etl` vs. `dw_elt` e gerar os gráficos das **3 análises de negócio**.

## Equipe

- *Preencher com os nomes dos integrantes e responsabilidades individuais.*
