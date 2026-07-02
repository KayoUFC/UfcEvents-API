-- ============================================================
-- UfcEvents – Views, Usuários e Exemplos de CRUD
-- PostgreSQL 16
-- ============================================================

-- Limpa qualquer transação abortada que possa estar pendente
-- na sessão do pgAdmin antes de executar o script.
ROLLBACK;


-- ============================================================
-- 1. VIEWS COMPLEXAS
-- ============================================================

-- ------------------------------------------------------------
-- VIEW 1: vw_painel_eventos
--
-- Visão analítica de cada evento com:
--   • dados do evento, categoria e local
--   • faturamento bruto dos pedidos pagos
--   • total de ingressos vendidos e % de ocupação em relação
--     à capacidade do local
--   • quantidade de check-ins realizados
--   • receita média por ingresso vendido
--
-- Tabelas envolvidas: evento, categoria, local, tipo_ingresso,
--   item_pedido, pedido, ingresso, checkin
-- ------------------------------------------------------------
DROP VIEW IF EXISTS vw_painel_eventos;

CREATE VIEW vw_painel_eventos AS
SELECT
    ev.id                                                         AS evento_id,
    ev.nome                                                       AS evento,
    ev.status,
    ev.data_hora_inicio,
    ev.data_hora_fim,
    c.nome                                                        AS categoria,
    l.nome                                                        AS local,
    l.capacidade_total,

    -- ingressos e ocupação
    COALESCE(SUM(ti.qtd_vendida), 0)                             AS total_ingressos_vendidos,
    ROUND(
        100.0 * COALESCE(SUM(ti.qtd_vendida), 0)
        / NULLIF(l.capacidade_total, 0), 1
    )                                                             AS pct_ocupacao,

    -- faturamento: soma dos subtotais de itens em pedidos pagos
    COALESCE(
        SUM(ip.subtotal)
        FILTER (WHERE p.status IN ('pago', 'reembolsado_parcial', 'reembolsado_total')),
        0
    )                                                             AS faturamento_bruto,

    -- descontos concedidos
    COALESCE(
        SUM(p.valor_desconto)
        FILTER (WHERE p.status IN ('pago', 'reembolsado_parcial', 'reembolsado_total')),
        0
    )                                                             AS total_descontos,

    -- receita líquida (bruto – descontos)
    COALESCE(
        SUM(ip.subtotal)
        FILTER (WHERE p.status IN ('pago', 'reembolsado_parcial', 'reembolsado_total')),
        0
    ) - COALESCE(
        SUM(p.valor_desconto)
        FILTER (WHERE p.status IN ('pago', 'reembolsado_parcial', 'reembolsado_total')),
        0
    )                                                             AS receita_liquida,

    -- ticket médio por ingresso vendido
    ROUND(
        COALESCE(
            SUM(ip.subtotal)
            FILTER (WHERE p.status IN ('pago', 'reembolsado_parcial', 'reembolsado_total')),
            0
        )
        / NULLIF(COALESCE(SUM(ti.qtd_vendida), 0), 0),
        2
    )                                                             AS ticket_medio,

    -- check-ins
    COUNT(DISTINCT ch.id)                                         AS total_checkins,

    -- taxa de presença (check-ins / ingressos emitidos)
    ROUND(
        100.0 * COUNT(DISTINCT ch.id)
        / NULLIF(COUNT(DISTINCT ing.id), 0), 1
    )                                                             AS pct_presenca,

    -- tipos de ingresso distintos ofertados
    COUNT(DISTINCT ti.id)                                         AS qtd_tipos_ingresso,

    -- pedidos ativos (excluindo cancelados)
    COUNT(DISTINCT p.id)
        FILTER (WHERE p.status NOT IN ('cancelado', 'pendente')) AS pedidos_concluidos

FROM evento ev
JOIN categoria c     ON c.id  = ev.categoria_id
JOIN local l         ON l.id  = ev.local_id
LEFT JOIN tipo_ingresso ti   ON ti.evento_id     = ev.id
LEFT JOIN item_pedido ip     ON ip.tipo_ingresso_id = ti.id
LEFT JOIN pedido p           ON p.id             = ip.pedido_id
LEFT JOIN ingresso ing       ON ing.item_pedido_id = ip.id
LEFT JOIN checkin ch         ON ch.ingresso_id   = ing.id

GROUP BY
    ev.id, ev.nome, ev.status, ev.data_hora_inicio, ev.data_hora_fim,
    c.nome, l.nome, l.capacidade_total;


-- ------------------------------------------------------------
-- VIEW 2: vw_historico_pedidos_usuario
--
-- Histórico completo de compras por usuário, com:
--   • dados do usuário e sua unidade acadêmica
--   • dados do pedido (status, valores, método de pagamento
--     mais recente, cupom utilizado)
--   • detalhes de cada item: evento, tipo de ingresso,
--     quantidade, preço unitário, subtotal
--   • status de cada ingresso individual gerado
--   • se houve check-in realizado para aquele ingresso
--
-- Tabelas envolvidas: usuario, unidade, pedido,
--   codigo_promocional, item_pedido, tipo_ingresso, evento,
--   categoria, ingresso, checkin, transacao
-- ------------------------------------------------------------
DROP VIEW IF EXISTS vw_historico_pedidos_usuario;

CREATE VIEW vw_historico_pedidos_usuario AS
SELECT
    -- usuário
    u.id                                AS usuario_id,
    u.matricula,
    u.nome                              AS usuario,
    u.tipo                              AS perfil,
    un.sigla                            AS unidade,

    -- pedido
    p.id                                AS pedido_id,
    p.criado_em,
    p.status                            AS status_pedido,
    p.valor_total,
    p.valor_desconto,
    cp.codigo                           AS cupom_aplicado,
    cp.tipo_desconto,

    -- método de pagamento mais recente do pedido
    (
        SELECT t.metodo_pagamento
        FROM transacao t
        WHERE t.pedido_id = p.id
        ORDER BY t.data_hora DESC
        LIMIT 1
    )                                   AS metodo_pagamento,

    -- item do pedido
    ip.id                               AS item_pedido_id,
    ip.quantidade,
    ip.preco_unitario,
    ip.subtotal,

    -- evento e tipo de ingresso
    ev.nome                             AS evento,
    ev.data_hora_inicio                 AS data_evento,
    ev.status                           AS status_evento,
    cat.nome                            AS categoria_evento,
    ti.nome                             AS tipo_ingresso,
    ti.modalidade,

    -- ingresso individual
    ing.id                              AS ingresso_id,
    ing.codigo_qr,
    ing.status                          AS status_ingresso,
    ing.data_emissao,

    -- check-in
    CASE WHEN ch.id IS NOT NULL THEN TRUE ELSE FALSE END AS fez_checkin,
    ch.data_hora_checkin,

    -- validador do check-in
    uval.nome                           AS validado_por

FROM usuario u
JOIN unidade un              ON un.id  = u.unidade_id
JOIN pedido p                ON p.usuario_id = u.id
LEFT JOIN codigo_promocional cp ON cp.id = p.codigo_promocional_id
JOIN item_pedido ip          ON ip.pedido_id = p.id
JOIN tipo_ingresso ti        ON ti.id  = ip.tipo_ingresso_id
JOIN evento ev               ON ev.id  = ti.evento_id
JOIN categoria cat           ON cat.id = ev.categoria_id
LEFT JOIN ingresso ing       ON ing.item_pedido_id = ip.id
LEFT JOIN checkin ch         ON ch.ingresso_id = ing.id
LEFT JOIN usuario uval       ON uval.id = ch.validado_por;


-- ============================================================
-- 2. USUÁRIOS DO BANCO
-- ============================================================

-- admin_ufcevents: acesso total ao schema público
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'admin_ufcevents') THEN
        CREATE ROLE admin_ufcevents LOGIN PASSWORD 'Admin@UFC2026!';
    END IF;
END$$;

DO $$BEGIN
    EXECUTE 'GRANT CONNECT ON DATABASE ' || current_database() || ' TO admin_ufcevents';
END$$;
GRANT USAGE  ON SCHEMA public       TO admin_ufcevents;
GRANT ALL PRIVILEGES ON ALL TABLES    IN SCHEMA public TO admin_ufcevents;
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public TO admin_ufcevents;
-- garante que tabelas futuras também sejam cobertas
ALTER DEFAULT PRIVILEGES IN SCHEMA public
    GRANT ALL ON TABLES    TO admin_ufcevents;
ALTER DEFAULT PRIVILEGES IN SCHEMA public
    GRANT ALL ON SEQUENCES TO admin_ufcevents;


-- readonly_ufcevents: somente leitura (SELECT) em todo o schema
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'readonly_ufcevents') THEN
        CREATE ROLE readonly_ufcevents LOGIN PASSWORD 'Readonly@UFC2026!';
    END IF;
END$$;

DO $$BEGIN
    EXECUTE 'GRANT CONNECT ON DATABASE ' || current_database() || ' TO readonly_ufcevents';
END$$;
GRANT USAGE  ON SCHEMA public          TO readonly_ufcevents;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO readonly_ufcevents;
ALTER DEFAULT PRIVILEGES IN SCHEMA public
    GRANT SELECT ON TABLES TO readonly_ufcevents;


-- ============================================================
-- 3. EXEMPLOS DE CRUD (consultas, inserções, atualizações
--    e remoções que uma aplicação executaria em produção)
--
-- Cada bloco está isolado num DO...EXCEPTION para que um erro
-- num exemplo não aborte os seguintes.
-- ============================================================


-- ------------------------------------------------------------
-- 3.1 CONSULTAS (SELECT)
-- ------------------------------------------------------------

-- 3.1.1  Painel completo de eventos: faturamento, ocupação e
--         presença, ordenado por receita líquida decrescente.
SELECT
    evento,
    status,
    categoria,
    local,
    capacidade_total,
    total_ingressos_vendidos,
    pct_ocupacao       || '%' AS ocupacao,
    faturamento_bruto,
    total_descontos,
    receita_liquida,
    ticket_medio,
    total_checkins,
    pct_presenca       || '%' AS presenca
FROM vw_painel_eventos
ORDER BY receita_liquida DESC;


-- 3.1.2  Histórico de pedidos de um usuário específico,
--         exibindo todos os ingressos e status de check-in.
SELECT
    pedido_id,
    status_pedido,
    criado_em::DATE         AS data_compra,
    evento,
    data_evento::DATE       AS data_evento,
    tipo_ingresso,
    quantidade,
    preco_unitario,
    subtotal,
    cupom_aplicado,
    valor_desconto,
    metodo_pagamento,
    codigo_qr,
    status_ingresso,
    fez_checkin,
    data_hora_checkin
FROM vw_historico_pedidos_usuario
WHERE usuario_id = 15
ORDER BY criado_em DESC;


-- 3.1.3  Eventos futuros confirmados com vagas disponíveis.
SELECT
    e.id,
    e.nome                              AS evento,
    e.data_hora_inicio,
    c.nome                              AS categoria,
    l.nome                              AS local,
    l.capacidade_total,
    COALESCE(SUM(ti.qtd_disponivel - ti.qtd_vendida), 0) AS vagas_restantes,
    MIN(CASE WHEN ti.preco > 0 THEN ti.preco END)        AS menor_preco,
    MAX(ti.preco)                                         AS maior_preco
FROM evento e
JOIN categoria c      ON c.id  = e.categoria_id
JOIN local l          ON l.id  = e.local_id
LEFT JOIN tipo_ingresso ti ON ti.evento_id = e.id
WHERE e.status IN ('planejado', 'confirmado')
  AND e.data_hora_inicio > NOW()
GROUP BY e.id, e.nome, e.data_hora_inicio, c.nome, l.nome, l.capacidade_total
HAVING COALESCE(SUM(ti.qtd_disponivel - ti.qtd_vendida), 0) > 0
ORDER BY e.data_hora_inicio;


-- 3.1.4  Ranking de usuários por valor total gasto.
SELECT
    u.nome,
    u.tipo,
    COUNT(DISTINCT p.id)    AS total_pedidos,
    SUM(p.valor_total)      AS valor_total_gasto,
    SUM(p.valor_desconto)   AS total_economizado
FROM usuario u
JOIN pedido p ON p.usuario_id = u.id
WHERE p.status IN ('pago', 'reembolsado_parcial', 'reembolsado_total')
GROUP BY u.id, u.nome, u.tipo
ORDER BY valor_total_gasto DESC
LIMIT 10;


-- ------------------------------------------------------------
-- 3.2 INSERÇÕES (INSERT)
-- ------------------------------------------------------------

-- 3.2.1  Cadastrar um novo usuário (idempotente via ON CONFLICT).
DO $$
BEGIN
    INSERT INTO usuario
        (matricula, nome, email, senha_hash, tipo, unidade_id)
    VALUES
        ('588085',
         'Kayo Guilherme Silva Barbosa',
         'kayo.barbosa@alu.ufc.br',
         '$2b$12$examplehashABCDEF1234567890examplehash1234',
         'aluno',
         1)
    ON CONFLICT (matricula) DO NOTHING;
    RAISE NOTICE '3.2.1 INSERT usuario: OK';
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE '3.2.1 INSERT usuario ERRO: %', SQLERRM;
END $$;


-- 3.2.2  Criar pedido com dois itens via CTE encadeada.
DO $$
BEGIN
    WITH novo_pedido AS (
        INSERT INTO pedido
            (usuario_id, codigo_promocional_id, status, valor_total, valor_desconto)
        VALUES
            (1, 1, 'pendente', 80.00, 0.00)
        RETURNING id
    )
    INSERT INTO item_pedido
        (pedido_id, tipo_ingresso_id, quantidade, preco_unitario, subtotal)
    SELECT np.id, 1, 2, 40.00, 80.00 FROM novo_pedido np
    UNION ALL
    SELECT np.id, 2, 1,  0.00,  0.00 FROM novo_pedido np;
    RAISE NOTICE '3.2.2 INSERT pedido + itens: OK';
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE '3.2.2 INSERT pedido + itens ERRO: %', SQLERRM;
END $$;


-- 3.2.3  Registrar check-in de um ingresso (idempotente).
DO $$
BEGIN
    INSERT INTO checkin (ingresso_id, data_hora_checkin, validado_por)
    VALUES (1, NOW(), 8)
    ON CONFLICT (ingresso_id) DO NOTHING;
    RAISE NOTICE '3.2.3 INSERT checkin: OK';
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE '3.2.3 INSERT checkin ERRO: %', SQLERRM;
END $$;


-- ------------------------------------------------------------
-- 3.3 ATUALIZAÇÕES (UPDATE)
-- ------------------------------------------------------------

-- 3.3.1  Confirmar pagamento: atualiza pedido, registra
--         transação, incrementa qtd_vendida e emite ingressos.
DO $$
DECLARE
    v_pedido_id INTEGER;
BEGIN
    SELECT MAX(id) INTO v_pedido_id
    FROM pedido
    WHERE usuario_id = 1 AND status = 'pendente';

    IF v_pedido_id IS NULL THEN
        RAISE NOTICE '3.3.1 Nenhum pedido pendente encontrado para usuario 1';
        RETURN;
    END IF;

    UPDATE pedido
    SET status = 'pago', valor_total = 80.00, valor_desconto = 0.00
    WHERE id = v_pedido_id;

    INSERT INTO transacao (pedido_id, valor, metodo_pagamento, status, gateway_id)
    VALUES (v_pedido_id, 80.00, 'pix', 'aprovada', 'gateway-uuid-exemplo-123');

    UPDATE tipo_ingresso SET qtd_vendida = qtd_vendida + 2 WHERE id = 1;
    UPDATE tipo_ingresso SET qtd_vendida = qtd_vendida + 1 WHERE id = 2;

    INSERT INTO ingresso (item_pedido_id, codigo_qr, status)
    SELECT ip.id, gen_random_uuid()::TEXT, 'emitido'
    FROM item_pedido ip,
         generate_series(1, ip.quantidade) AS gs
    WHERE ip.pedido_id = v_pedido_id
      AND NOT EXISTS (SELECT 1 FROM ingresso WHERE item_pedido_id = ip.id);

    RAISE NOTICE '3.3.1 Pagamento confirmado para pedido %', v_pedido_id;
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE '3.3.1 ERRO: %', SQLERRM;
END $$;


-- 3.3.2  Cancelar evento e seus ingressos emitidos.
DO $$
BEGIN
    UPDATE evento SET status = 'cancelado' WHERE id = 30;

    UPDATE ingresso SET status = 'cancelado'
    WHERE status = 'emitido'
      AND id IN (
          SELECT ing.id
          FROM ingresso ing
          JOIN item_pedido ip   ON ip.id  = ing.item_pedido_id
          JOIN tipo_ingresso ti ON ti.id  = ip.tipo_ingresso_id
          WHERE ti.evento_id = 30
      );

    RAISE NOTICE '3.3.2 Evento 30 cancelado: OK';
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE '3.3.2 ERRO: %', SQLERRM;
END $$;


-- 3.3.3  Reembolso total de um pedido.
DO $$
BEGIN
    UPDATE pedido SET status = 'reembolsado_total' WHERE id = 34;

    UPDATE ingresso SET status = 'cancelado'
    WHERE id IN (
        SELECT ing.id FROM ingresso ing
        JOIN item_pedido ip ON ip.id = ing.item_pedido_id
        WHERE ip.pedido_id = 34
    );

    INSERT INTO reembolso_item
        (item_pedido_id, valor_reembolsado, motivo, status)
    SELECT ip.id, ip.subtotal,
           'Reembolso total solicitado pelo usuário', 'aprovado'
    FROM item_pedido ip
    WHERE ip.pedido_id = 34
      AND NOT EXISTS (SELECT 1 FROM reembolso_item WHERE item_pedido_id = ip.id);

    UPDATE transacao SET status = 'estornada'
    WHERE pedido_id = 34 AND status = 'aprovada';

    RAISE NOTICE '3.3.3 Reembolso total do pedido 34: OK';
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE '3.3.3 ERRO: %', SQLERRM;
END $$;


-- 3.3.4  Atualizar dados de perfil de um usuário.
DO $$
BEGIN
    UPDATE usuario
    SET nome  = 'Kayo G. S. Barbosa',
        email = 'kayo.barbosa.novo@alu.ufc.br'
    WHERE matricula = '588085';

    RAISE NOTICE '3.3.4 UPDATE usuario: OK';
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE '3.3.4 ERRO: %', SQLERRM;
END $$;


-- ------------------------------------------------------------
-- 3.4 REMOÇÕES (DELETE)
-- ------------------------------------------------------------

-- 3.4.1  Remover um telefone cadastrado por um usuário.
DO $$
BEGIN
    DELETE FROM usuario_telefone
    WHERE usuario_id = 1 AND telefone = '55119278742';

    RAISE NOTICE '3.4.1 DELETE telefone: OK (% linhas)', FOUND::INT;
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE '3.4.1 ERRO: %', SQLERRM;
END $$;


-- 3.4.2  Limpar pedidos pendentes antigos (limpeza de dados).
DO $$
BEGIN
    DELETE FROM pedido
    WHERE usuario_id = 1
      AND status IN ('pendente', 'cancelado')
      AND criado_em < NOW() - INTERVAL '1 hour';

    RAISE NOTICE '3.4.2 DELETE pedidos antigos: OK';
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE '3.4.2 ERRO: %', SQLERRM;
END $$;


-- 3.4.3  Revogar cupom expirado sem uso.
DO $$
BEGIN
    DELETE FROM uso_cupom
    WHERE codigo_promocional_id = 125
      AND pedido_id IN (
          SELECT id FROM pedido WHERE status IN ('pendente', 'cancelado')
      );

    DELETE FROM codigo_promocional
    WHERE id = 125
      AND validade < CURRENT_DATE
      AND total_usado = 0;

    RAISE NOTICE '3.4.3 DELETE cupom expirado: OK';
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE '3.4.3 ERRO: %', SQLERRM;
END $$;


-- ============================================================
-- FIM DO ARQUIVO
-- ============================================================