-- создание таблицы NOVA_DATA.user_events
CREATE TABLE IF NOT EXISTS NOVA_DATA.user_events
(
    user_id      UInt32,   
    event_type   String,   
    points_spent UInt32,   
    event_time   DateTime 
)
ENGINE = MergeTree()
ORDER BY (event_time, user_id)
TTL event_time + INTERVAL 30 DAY;





-- создание агрегированной таблицы NOVA_DATA.aggregate_user_events
CREATE TABLE IF NOT EXISTS NOVA_DATA.aggregate_user_events
(
    event_date     Date,
    event_type     String,
    unique_users   AggregateFunction(uniq, UInt32),
    total_spent    AggregateFunction(sum, UInt32),  
    total_actions  AggregateFunction(count, UInt64)
)
ENGINE = AggregatingMergeTree()
ORDER BY (event_date, event_type)
TTL event_date + INTERVAL 180 DAY;



-- создание Materialized View
CREATE MATERIALIZED VIEW IF NOT EXISTS NOVA_DATA.mv_user_events
TO NOVA_DATA.aggregate_user_events
AS
SELECT
    toDate(event_time) AS event_date,
    event_type,
    uniqState(user_id) AS unique_users,
    sumState(points_spent) AS total_spent, 
    countState(user_id) AS total_actions
FROM NOVA_DATA.user_events
GROUP BY event_date, event_type;



-- Запрос для вставки тестовых данных
INSERT INTO NOVA_DATA.user_events (user_id, event_type, points_spent, event_time) VALUES
(1, 'login', 0, now() - INTERVAL 10 DAY),
(2, 'signup', 0, now() - INTERVAL 10 DAY),
(3, 'login', 0, now() - INTERVAL 10 DAY),
(1, 'login', 0, now() - INTERVAL 7 DAY),
(2, 'login', 0, now() - INTERVAL 7 DAY),
(3, 'purchase', 30, now() - INTERVAL 7 DAY),
(1, 'purchase', 50, now() - INTERVAL 5 DAY),
(2, 'logout', 0, now() - INTERVAL 5 DAY),
(4, 'login', 0, now() - INTERVAL 5 DAY),
(1, 'login', 0, now() - INTERVAL 3 DAY),
(3, 'purchase', 70, now() - INTERVAL 3 DAY),
(5, 'signup', 0, now() - INTERVAL 3 DAY),
(2, 'purchase', 20, now() - INTERVAL 1 DAY),
(4, 'logout', 0, now() - INTERVAL 1 DAY),
(5, 'login', 0, now() - INTERVAL 1 DAY),
(1, 'purchase', 25, now()),
(2, 'login', 0, now()),
(3, 'logout', 0, now()),
(6, 'signup', 0, now()),
(6, 'purchase', 100, now());




-- запрос с группировками по быстрой аналитике по дням
SELECT 
    event_date,
    event_type,
    uniqMerge(unique_users) AS unique_users,
    sumMerge(total_spent) AS total_spent,
    countMerge(total_actions) AS total_actions
FROM NOVA_DATA.aggregate_user_events
GROUP BY event_date, event_type
ORDER BY event_date DESC, event_type;





-- запрос, показывающий:
-- Retention: сколько пользователей вернулись в течение следующих 7 дней.
-- Формат результата - total_users_day_0|returned_in_7_days|retention_7d_percent|
WITH 
    SELECT 
        user_id,
        min(toDate(event_time)) as first_date
    FROM NOVA_DATA.user_events
    GROUP BY user_id
),
returned_users AS (
    SELECT DISTINCT
        f.user_id
    FROM first_dates f
    INNER JOIN NOVA_DATA.user_events u 
        ON f.user_id = u.user_id
    WHERE toDate(u.event_time) > f.first_date
        AND toDate(u.event_time) <= f.first_date + 7
)
SELECT 
    (SELECT count(*) FROM first_dates) AS total_users_day_0,
    (SELECT count(*) FROM returned_users) AS returned_in_7_days,
    round(
        (SELECT count(*) FROM returned_users) * 100.0 / 
        (SELECT count(*) FROM first_dates), 
        2
    ) AS retention_7d_percent;
SELECT 
    user_id,
    min(toDate(event_time)) as first_date,
    max(toDate(event_time)) as last_date,
    count(*) as events
FROM NOVA_DATA.user_events
GROUP BY user_id
ORDER BY user_id;