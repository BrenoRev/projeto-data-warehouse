# Modelagem Dimensional (Esquema Estrela) e Dicionário de Dados

Este documento formaliza o modelo dimensional do **Data Warehouse de Febre de Chikungunya (SINAN 2024–2026)** segundo a terminologia de Elmasri & Navathe, bem como as regras de transformação validadas contra o [perfilamento comparativo](perfilamento_comparativo.md).

---

## 1. Visão Geral do Esquema Estrela

- **Banco de destino:** PostgreSQL (executado localmente no Google Colab).
- **Schemas separados para comparação:** `dw_etl` (populado pelo pipeline ETL em Python/pandas) e `dw_elt` (populado pelo pipeline ELT via tabelas `stg_*` e SQL no banco).
- **Grão da Tabela Fato (`fato_notificacao`):** uma notificação individual de caso suspeito ou confirmado de Chikungunya, após remoção das 336 duplicatas exatas (**821.092 registros** esperados no período 2024–2026).
- **Dimensões em múltiplos papéis (*Role-Playing Dimensions*):**
  - `dim_tempo` é referenciada em dois papéis: `sk_tempo_notificacao` (`DT_NOTIFIC`) e `sk_tempo_sintomas` (`DT_SIN_PRI`).
  - `dim_localidade` é referenciada em dois papéis: `sk_localidade_notificacao` (`ID_MUNICIP`) e `sk_localidade_residencia` (`ID_MN_RESI`).

### Hierarquias das Dimensões
- **`dim_tempo`**: Dia → Semana Epidemiológica (MMWR) → Mês → Trimestre → Ano Civil.
- **`dim_localidade`**: Município → Região de Saúde → Macrorregião de Saúde → UF → Região.

---

## 2. Regras de Transformação (Baseadas no Perfilamento Real)

Todas as regras abaixo são aplicadas de forma equivalente no **ETL (pandas)** e no **ELT (SQL)** para garantir resultados idênticos:

| # | Regra | Origem / Problema Observado | Tratamento Definido |
|---|---|---|---|
| 1 | **Remoção de duplicatas exatas** | 186 (2024) + 105 (2025) + 45 (2026) = 336 linhas idênticas | Deduplicar considerando todas as 122 colunas; registrar contagem antes/depois (821.428 → 821.092). Manter `NDUPLIC_N` como atributo informativo/rastreio. |
| 2 | **Padronização de datas** | `DT_ENCERRA < DT_NOTIFIC` em 46 registros (26 em 2024, 20 em 2025); `DT_OBITO < DT_SIN_PRI` em 1 registro (2024); `DT_SIN_PRI > DT_NOTIFIC` = 0 | Converter `DT_NOTIFIC` e `DT_SIN_PRI` para `DATE`. Calcular `dias_sintoma_ate_notificacao = DT_NOTIFIC - DT_SIN_PRI`. Para `dias_notificacao_ate_encerramento`, atribuir `NULL` quando `DT_ENCERRA` for vazio ou `< DT_NOTIFIC` (evita descartar a notificação inteira). |
| 3 | **Decodificação de `NU_IDADE_N`** | Prefixo de unidade (`1`=hora, `2`=dia, `3`=mês, `4`=ano) + 6 registros de 2 dígitos sem prefixo (`38, 35, 23, 38, 11, 43`) | Se 4 dígitos iniciando em `1`, `2` ou `3` → `0` anos; se `4xxx` → `xxx` anos; se 2 dígitos (`11`–`43`) → valor direto em anos. Derivar `faixa_etaria` oficial (`< 1 ano`, `1–4`, `5–9`, `10–14`, `15–19`, `20–39`, `40–59`, `60–69`, `70–79`, `80+`). |
| 4 | **Harmonização do ES (`TP_SISTEMA = 0`)** | ES usa `0` onde SINAN usa vazio (`CS_ESCOL_N`, `CLINC_CHIK`, `EVOLUCAO`, `CRITERIO`, `CLASSI_FIN`), `A920` em vez de `A92.0` e `ID_REGIONA` CIR (5 dígitos) | Normalizar `ID_AGRAVO` (`A920` → `A92.0`); ignorar `ID_REGIONA` e derivar Região de Saúde/Macrorregião via `tb_municip` + `rl_municip_regsaud` + `rl_regsaud_macsaud`; mapear `0` para `"Ignorado/Branco"` nos campos onde `0` não é categoria válida (exceto `CS_ESCOL_N`, onde `0 = Analfabeto` conforme `Escolarnet.cnv`). |
| 5 | **Normalização de `CS_ESCOL_N`** | Valores com zero à esquerda (`05`, `06`, `07`) misturados com `5`, `6`, `7` | Remover zeros à esquerda antes de decodificar (`'05'` → `'5'`), mantendo `'0'` como `Analfabeto` e `'10'` como `Não se aplica` conforme `Escolarnet.cnv`. |
| 6 | **Tradução de domínios (`.cnv` + PDF)** | `CLASSI_FIN` tem `13` (Chikungunya), `5` (Descartado), `0` e `8` (Inconclusivo); `CRITERIO` tem `1`, `2`, `3` e `0` | Usar tabelas `.cnv` como fonte autoritativa: `CLASSI_FIN` (`13`=Chikungunya, `5`=Descartado, `8`=Inconclusivo, `0`/vazio=`Ignorado/Branco`); `CRITERIO` (`1`=Laboratorial, `2`=Clínico-epidemiológico, `3`=Em investigação, `0`/vazio=`Ignorado/Branco`); `EVOLUCAO` (`1`=Cura, `2`=Óbito pelo agravo, `3`=Óbito por outras causas, `4`=Óbito em investigação, `0`/`9`/vazio=`Ignorado/Branco`). |
| 7 | **Preservação de Ignorado/Branco** | Alto percentual de vazios e código `9` (ex.: `CS_ESCOL_N`, `HOSPITALIZ`, `EVOLUCAO`) | Não apagar registros com campos nulos ou `9`; mapear explicitamente para a categoria `"Ignorado/Branco"` nas dimensões. |
| 8 | **Normalização de chaves externas** | `ID_MUNICIP` (6 dígitos) vs. SIDRA (7 dígitos); `ID_UNIDADE` vs. `CO_CNES` (zeros à esquerda inconsistentes); decimais com vírgula na Base Territorial; `"..."` no SIDRA | `CO_MUNICIP` (6 dígitos) liga SINAN à `tb_municip`, e `CO_MUNICDV` (7 dígitos) liga `tb_municip` ao SIDRA. `ID_UNIDADE` e `CO_CNES` padronizados com `LPAD(..., 7, '0')` como `TEXT`; unidades ausentes (~0,5%) apontam para `sk_unidade = 0` (`"Unidade não identificada"`). Vírgulas decimais trocadas por `.` e `"..."` convertido para `NULL`. |
| 9 | **Chaves substitutas (*Surrogate Keys*)** | Chaves naturais compostas ou textuais nas dimensões | Gerar chaves inteiras sequenciais (`SERIAL` / `ROW_NUMBER()`) em todas as dimensões. |

---

## 3. Dicionário de Dados do Data Warehouse

### 3.1 Tabela Fato: `fato_notificacao`
| Coluna | Tipo | Descrição | Domínio / Exemplo | Origem (Coluna e Ano) | Regra de Transformação |
|---|---|---|---|---|---|
| `sk_notificacao` | `BIGINT` (PK) | Chave substituta da notificação | `1` .. `821092` | Gerada no DW (2024–2026) | Sequencial após deduplicação |
| `sk_tempo_notificacao` | `INT` (FK) | FK para `dim_tempo` (data da notificação) | FK válida em `dim_tempo` | `DT_NOTIFIC` (2024–2026) | Lookup em `dim_tempo.data_completa` |
| `sk_tempo_sintomas` | `INT` (FK) | FK para `dim_tempo` (início dos sintomas) | FK válida em `dim_tempo` | `DT_SIN_PRI` (2024–2026) | Lookup em `dim_tempo.data_completa` |
| `sk_localidade_notificacao` | `INT` (FK) | FK para `dim_localidade` (município notificante) | FK válida em `dim_localidade` | `ID_MUNICIP` (2024–2026) | Lookup por `co_municip_6` |
| `sk_localidade_residencia` | `INT` (FK) | FK para `dim_localidade` (município de residência) | FK válida em `dim_localidade` | `ID_MN_RESI` (2024–2026) | Lookup por `co_municip_6` |
| `sk_paciente_perfil` | `INT` (FK) | FK para `dim_paciente_perfil` | FK válida em `dim_paciente_perfil` | `CS_SEXO`, `NU_IDADE_N`, `CS_RACA`, `CS_ESCOL_N`, `CS_GESTANT` | Lookup pela combinação padronizada |
| `sk_classificacao` | `INT` (FK) | FK para `dim_classificacao` | FK válida em `dim_classificacao` | `CLASSI_FIN`, `CRITERIO`, `EVOLUCAO`, `HOSPITALIZ`, `CLINC_CHIK` | Lookup pela combinação padronizada |
| `sk_unidade` | `INT` (FK) | FK para `dim_unidade` (estabelecimento CNES) | FK válida (`0` = não identificada) | `ID_UNIDADE` (2024–2026) | `LPAD(trim(ID_UNIDADE), 7, '0')` ou `0` |
| `ano_arquivo_origem` | `SMALLINT` | Ano epidemiológico do arquivo de origem | `2024`, `2025`, `2026` | Nome do arquivo (`CHIKBR24/25/26`) | Atribuído na extração |
| `id_agravo_padronizado` | `VARCHAR(10)` | Código CID-10 padronizado | `A92.0` | `ID_AGRAVO` (2024–2026) | `A920` → `A92.0` |
| `tp_sistema` | `VARCHAR(10)` | Sistema de origem da notificação | `2` (SINAN), `0` (e-SUS VS), `IGN` | `TP_SISTEMA` (2024–2026) | Vazio → `IGN` |
| `qtd_notificacoes` | `SMALLINT` | Medida aditiva de contagem | `1` | Derivada | Constante `1` por notificação |
| `flag_confirmado` | `SMALLINT` | Indicador de caso confirmado | `0` ou `1` | `CLASSI_FIN` (2024–2026) | `1` se `CLASSI_FIN = '13'`, senão `0` |
| `flag_obito_agravo` | `SMALLINT` | Indicador de óbito por Chikungunya | `0` ou `1` | `EVOLUCAO` (2024–2026) | `1` se `EVOLUCAO = '2'`, senão `0` |
| `flag_hospitalizado` | `SMALLINT` | Indicador de hospitalização | `0` ou `1` | `HOSPITALIZ` (2024–2026) | `1` se `HOSPITALIZ = '1'`, senão `0` |
| `dias_sintoma_ate_notificacao` | `INT` | Intervalo entre sintomas e notificação | `>= 0` | `DT_NOTIFIC`, `DT_SIN_PRI` | `DT_NOTIFIC - DT_SIN_PRI` |
| `dias_notificacao_ate_encerramento` | `INT` | Intervalo entre notificação e encerramento | `>= 0` ou `NULL` | `DT_ENCERRA`, `DT_NOTIFIC` | `NULL` se vazio ou `< DT_NOTIFIC` |
| `idade_anos` | `SMALLINT` | Idade do paciente em anos completos | `0` a `120` | `NU_IDADE_N` (2024–2026) | Decodificação prefixo `1/2/3/4` e 2 dígitos |

### 3.2 Dimensão: `dim_tempo`
| Coluna | Tipo | Descrição | Domínio / Exemplo | Origem | Regra de Transformação |
|---|---|---|---|---|---|
| `sk_tempo` | `INT` (PK) | Chave substituta temporal | `1` .. `N` | Gerada a partir das datas únicas | Sequencial por `data_completa` |
| `data_completa` | `DATE` | Data no calendário civil | `2023-12-31` .. `2026-11-02` | `DT_NOTIFIC`, `DT_SIN_PRI` | União distinta das datas convertidas |
| `dia` | `SMALLINT` | Dia do mês | `1` .. `31` | Derivada de `data_completa` | `EXTRACT(DAY)` |
| `mes` | `SMALLINT` | Mês do ano | `1` .. `12` | Derivada de `data_completa` | `EXTRACT(MONTH)` |
| `nome_mes` | `VARCHAR(15)` | Nome do mês em português | `Janeiro` .. `Dezembro` | Derivada de `mes` | Mapeamento 1..12 |
| `trimestre` | `SMALLINT` | Trimestre civil | `1` .. `4` | Derivada de `data_completa` | `EXTRACT(QUARTER)` |
| `ano_civil` | `SMALLINT` | Ano do calendário civil | `2023` .. `2026` | Derivada de `data_completa` | `EXTRACT(YEAR)` |
| `semana_epidemiologica` | `SMALLINT` | Número da semana epidemiológica | `1` .. `53` | Calculada pela regra MMWR | Domingo–sábado; SE 1 tem >= 4 dias no ano |
| `ano_epidemiologico` | `SMALLINT` | Ano epidemiológico da semana | `2024` .. `2026` | Calculada pela regra MMWR | Ano referente à SE MMWR |
| `semana_epi_codigo` | `VARCHAR(6)` | Código ano+semana | `202401` .. `202644` | Calculada | `ano_epi * 100 + se` (2 dígitos) |

### 3.3 Dimensão: `dim_localidade`
| Coluna | Tipo | Descrição | Domínio / Exemplo | Origem | Regra de Transformação |
|---|---|---|---|---|---|
| `sk_localidade` | `INT` (PK) | Chave substituta geográfica | `1` .. `5725` | Gerada no DW | Sequencial por `co_municip_6` |
| `co_municip_6` | `VARCHAR(6)` | Código IBGE/DATASUS (6 dígitos) | `261160` (Recife) | `tb_municip.CO_MUNICIP` | Texto 6 caracteres |
| `co_municip_7` | `VARCHAR(7)` | Código IBGE com DV (7 dígitos) | `2611606` | `tb_municip.CO_MUNICDV` | Texto 7 caracteres |
| `nome_municipio` | `VARCHAR(100)` | Nome do município ou RA/Ignorado | `Recife` | `tb_municip.DS_NOMEPAD` | Trim |
| `co_regsaud` | `VARCHAR(10)` | Código da Região de Saúde (CIR) | `26001` ou `Não informado` | `rl_municip_regsaud` + `tb_regsaud` | Join por `CO_MUNICIP` |
| `nome_regsaud` | `VARCHAR(120)` | Nome da Região de Saúde | `1ª Região - Recife` | `tb_regsaud.DS_NOMEPAD` | Vazio/ausente → `Não informado` |
| `co_macsaud` | `VARCHAR(10)` | Código da Macrorregião de Saúde | `2601` ou `Não informado` | `rl_regsaud_macsaud` + `tb_macsaud` | Join por `CO_REGSAUD` |
| `nome_macsaud` | `VARCHAR(120)` | Nome da Macrorregião de Saúde | `Metropolitana` | `tb_macsaud.DS_NOMEPAD` | Vazio/ausente → `Não informado` |
| `sg_uf` | `VARCHAR(2)` | Sigla da UF | `PE`, `SP`, `ES`, etc. | `tb_uf.CO_SIGLA` | Join por `CO_UF` |
| `nome_uf` | `VARCHAR(50)` | Nome da UF | `Pernambuco` | `tb_uf.DS_NOMEPAD` | Trim |
| `nome_regiao` | `VARCHAR(30)` | Grande Região do Brasil | `Nordeste`, `Sudeste`, etc. | `tb_regiao.DS_NOMEPAD` | Join por `CO_REGIAO` |
| `co_status` | `VARCHAR(10)` | Status territorial DATASUS | `ATIVO`, `REG ADM`, `IGNR` | `tb_municip.CO_STATUS` | Preserva membros especiais |
| `pop_2024` | `INT` | População estimada 2024 | Inteiro ou `NULL` | `sidra_6579` (`D3C='2024'`) | Join por `D1C = co_municip_7`; `"..."` → `NULL` |
| `pop_2025` | `INT` | População estimada 2025 | Inteiro ou `NULL` | `sidra_6579` (`D3C='2025'`) | Join por `D1C = co_municip_7`; `"..."` → `NULL` |
| `pop_2026` | `INT` | População estimada 2026 | Inteiro ou `NULL` | `sidra_6579` (`D3C='2026'`) | Join por `D1C = co_municip_7`; `"..."` → `NULL` |
| `latitude` | `NUMERIC(10,6)` | Latitude do município | `-8.047562` | `tb_municip.NU_LATITUD` | `replace(',', '.')::numeric` |
| `longitude` | `NUMERIC(10,6)` | Longitude do município | `-34.876964` | `tb_municip.NU_LONGIT` | `replace(',', '.')::numeric` |

### 3.4 Dimensão: `dim_paciente_perfil`
| Coluna | Tipo | Descrição | Domínio / Exemplo | Origem | Regra de Transformação |
|---|---|---|---|---|---|
| `sk_paciente_perfil` | `INT` (PK) | Chave substituta do perfil | `1` .. `N` | Gerada no DW | Sequencial pela combinação distinta |
| `sexo_cod` | `VARCHAR(3)` | Código padronizado de sexo | `F`, `M`, `I` | `CS_SEXO` (2024–2026) | Vazio → `I` |
| `sexo_desc` | `VARCHAR(20)` | Rótulo de sexo | `Feminino`, `Masculino`, `Ignorado/Branco` | `Sexo.cnv` | Mapeamento oficial |
| `faixa_etaria` | `VARCHAR(20)` | Faixa etária derivada | `< 1 ano`, `1–4`, ..., `80+` | `NU_IDADE_N` (2024–2026) | Derivada de `idade_anos` |
| `ordem_faixa_etaria` | `SMALLINT` | Ordem para ordenação em gráficos | `1` .. `10` | Derivada | 1 (`< 1 ano`) a 10 (`80+`) |
| `raca_cod` | `VARCHAR(3)` | Código de raça/cor | `1`..`5`, `9` | `CS_RACA` (2024–2026) | Vazio/`0` → `9` |
| `raca_desc` | `VARCHAR(30)` | Rótulo de raça/cor | `Branca`, `Preta`, `Amarela`, `Parda`, `Indígena`, `Ignorado/Branco` | `Raca.cnv` | Mapeamento oficial |
| `escolaridade_cod` | `VARCHAR(3)` | Código de escolaridade | `0`..`8`, `10`, `9` | `CS_ESCOL_N` (2024–2026) | `lstrip('0')` (mantendo `'0'`); vazio/`99` → `9` |
| `escolaridade_desc` | `VARCHAR(50)` | Rótulo de escolaridade | `Analfabeto`, `Ensino médio completo`, ..., `Ignorado/Branco` | `Escolarnet.cnv` | Mapeamento oficial |
| `gestante_cod` | `VARCHAR(3)` | Código de idade gestacional | `1`..`6`, `9` | `CS_GESTANT` (2024–2026) | Vazio/`0` → `9` |
| `gestante_desc` | `VARCHAR(40)` | Rótulo de gestante | `1º Trimestre`, `Não`, `Não se aplica`, `Ignorado/Branco` | `gestante.cnv` | Mapeamento oficial |

### 3.5 Dimensão: `dim_classificacao`
| Coluna | Tipo | Descrição | Domínio / Exemplo | Origem | Regra de Transformação |
|---|---|---|---|---|---|
| `sk_classificacao` | `INT` (PK) | Chave substituta de classificação | `1` .. `N` | Gerada no DW | Sequencial pela combinação distinta |
| `classi_fin_cod` | `VARCHAR(3)` | Código da classificação final | `13`, `5`, `8`, `9` | `CLASSI_FIN` (2024–2026) | Vazio/`0` → `9` |
| `classi_fin_desc` | `VARCHAR(30)` | Rótulo da classificação final | `Chikungunya`, `Descartado`, `Inconclusivo`, `Ignorado/Branco` | `Classchik.cnv` + PDF | Mapeamento oficial |
| `criterio_cod` | `VARCHAR(3)` | Código do critério de confirmação | `1`, `2`, `3`, `9` | `CRITERIO` (2024–2026) | Vazio/`0` → `9` |
| `criterio_desc` | `VARCHAR(35)` | Rótulo do critério | `Laboratorial`, `Clínico-epidemiológico`, `Em investigação`, `Ignorado/Branco` | `Confdesc.cnv` + PDF | Mapeamento oficial |
| `evolucao_cod` | `VARCHAR(3)` | Código da evolução do caso | `1`..`4`, `9` | `EVOLUCAO` (2024–2026) | Vazio/`0` → `9` |
| `evolucao_desc` | `VARCHAR(35)` | Rótulo da evolução | `Cura`, `Óbito pelo agravo notificado`, ..., `Ignorado/Branco` | `evochik.cnv` | Mapeamento oficial |
| `hospitaliz_cod` | `VARCHAR(3)` | Código de hospitalização | `1`, `2`, `9` | `HOSPITALIZ` (2024–2026) | Vazio/`0` → `9` |
| `hospitaliz_desc` | `VARCHAR(25)` | Rótulo de hospitalização | `Sim`, `Não`, `Ignorado/Branco` | `Sim_nao.cnv` | Mapeamento oficial |
| `clinc_chik_cod` | `VARCHAR(3)` | Código de forma clínica | `1`, `2`, `9` | `CLINC_CHIK` (2024–2026) | Vazio/`0` → `9` |
| `clinc_chik_desc` | `VARCHAR(25)` | Rótulo de forma clínica | `Aguda`, `Crônica`, `Ignorado/Branco` | `Clinic_chi.cnv` | Mapeamento oficial |

### 3.6 Dimensão: `dim_unidade`
| Coluna | Tipo | Descrição | Domínio / Exemplo | Origem | Regra de Transformação |
|---|---|---|---|---|---|
| `sk_unidade` | `INT` (PK) | Chave substituta da unidade | `0` (não identificada), `1`..`N` | Gerada no DW | `0` reservado para não identificadas |
| `co_cnes` | `VARCHAR(7)` | Código CNES padronizado | `0000000` .. `9999999` | `cnes_estabelecimentos_recorte_chik.csv` (`CO_CNES`) | `LPAD(trim(CO_CNES), 7, '0')` |
| `nome_fantasia` | `VARCHAR(150)` | Nome fantasia do estabelecimento | Texto ou `Unidade não identificada` | `NO_FANTASIA` | Trim; `sk=0` → `Unidade não identificada` |
| `tp_unidade_cod` | `VARCHAR(5)` | Código do tipo de unidade | `01`, `02`, `05`, etc. | `TP_UNIDADE` | `LPAD(2)` ou texto |
| `tp_unidade_desc` | `VARCHAR(100)` | Descrição do tipo de unidade | `Hospital Geral`, `Centro de Saúde/UBS` | `TipoUnidade.cnv` | Mapeamento oficial |
| `co_municipio_gestor` | `VARCHAR(6)` | Município gestor da unidade | `261160` | `CO_MUNICIPIO_GESTOR` | 6 dígitos |
| `esfera_adm` | `VARCHAR(30)` | Esfera administrativa / gestão | `E`, `M`, `D`, `P` | `TP_GESTAO` / `CO_NATUREZA_JUR` | Padronizado |
