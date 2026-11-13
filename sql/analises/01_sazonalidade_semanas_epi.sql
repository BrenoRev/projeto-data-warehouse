-- ============================================================================
-- Análise 1: Sazonalidade e Evolução Temporal por Semana Epidemiológica
-- Pergunta de negócio: Como evoluem as notificações e confirmações de
-- chikungunya ao longo das semanas epidemiológicas de 2024, 2025 e 2026
-- (no recorte comparável SE 01–43) e quais são os picos sazonais?
-- ============================================================================

SELECT
    t.ano_epidemiologico,
    t.semana_epidemiologica,
    SUM(f.qtd_notificacoes) AS total_notificacoes,
    SUM(f.flag_confirmado) AS total_confirmados,
    ROUND(100.0 * SUM(f.flag_confirmado) / NULLIF(SUM(f.qtd_notificacoes), 0), 2) AS taxa_confirmacao_pct
FROM dw_elt.fato_notificacao f
JOIN dw_elt.dim_tempo t ON f.sk_tempo_sintomas = t.sk_tempo
WHERE t.ano_epidemiologico IN (2024, 2025, 2026)
GROUP BY t.ano_epidemiologico, t.semana_epidemiologica
ORDER BY t.ano_epidemiologico, t.semana_epidemiologica;

-- Comparativo consolidado no mesmo recorte (SE 01 a 43) para evitar viés de 2026 parcial
SELECT
    t.ano_epidemiologico,
    SUM(f.qtd_notificacoes) AS notificacoes_se_1_43,
    SUM(f.flag_confirmado) AS confirmados_se_1_43,
    SUM(f.flag_hospitalizado) AS hospitalizados_se_1_43,
    SUM(f.flag_obito_agravo) AS obitos_se_1_43
FROM dw_elt.fato_notificacao f
JOIN dw_elt.dim_tempo t ON f.sk_tempo_sintomas = t.sk_tempo
WHERE t.ano_epidemiologico IN (2024, 2025, 2026)
  AND t.semana_epidemiologica <= 43
GROUP BY t.ano_epidemiologico
ORDER BY t.ano_epidemiologico;
