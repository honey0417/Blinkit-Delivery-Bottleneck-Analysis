-- A4a: Count orders whose store does not exist

SELECT COUNT(*) AS missing_store_orders
FROM orders AS o
LEFT JOIN dark_stores AS ds
    ON o.store_id = ds.store_id
WHERE ds.store_id IS NULL;
-- A4b: Count orders for every dark store

SELECT
    ds.store_id,
    ds.store_name,
    COUNT(o.order_id) AS total_orders
FROM dark_stores AS ds
LEFT JOIN orders AS o
    ON ds.store_id = o.store_id
GROUP BY ds.store_id, ds.store_name
ORDER BY total_orders ASC;
-- A4c: Compare COUNT(*) with COUNT(order_id)

SELECT
    ds.store_id,
    ds.store_name,
    COUNT(*) AS total_orders
FROM dark_stores AS ds
LEFT JOIN orders AS o
    ON ds.store_id = o.store_id
GROUP BY ds.store_id, ds.store_name
ORDER BY total_orders ASC;
-- A5: Transaction demonstration

START TRANSACTION;

-- Step 1: Count orders for store 16 in week 8
SELECT COUNT(*) AS store16_week8_orders
FROM orders
WHERE store_id = 16 AND order_week = 8;

-- Step 2: Delete those orders
DELETE FROM orders
WHERE store_id = 16 AND order_week = 8;

-- Step 3: Check total orders after deletion
SELECT COUNT(*) AS orders_after_delete
FROM orders;

-- Step 4: Roll back the deletion
ROLLBACK;

-- Step 5: Confirm original total is restored
SELECT COUNT(*) AS orders_after_rollback
FROM orders;

-- C1: Delivery performance by city

SELECT
    c.city,
    COUNT(o.order_id) AS orders,
    ROUND(100.0 * SUM(o.within_10_min) / COUNT(*), 1) AS compliance_pct,
    ROUND(AVG(o.delivery_minutes), 2) AS avg_delivery_minutes
FROM orders AS o
JOIN dark_stores AS ds
    ON o.store_id = ds.store_id
JOIN clusters AS c
    ON ds.cluster_id = c.cluster_id
GROUP BY c.city
ORDER BY c.city;
-- C2: Delivery performance by hour

SELECT
    order_hour,
    COUNT(*) AS orders,
    ROUND(100.0 * SUM(within_10_min) / COUNT(*), 1) AS compliance_pct,
    ROUND(AVG(delivery_minutes), 2) AS avg_delivery_minutes
FROM orders
GROUP BY order_hour
ORDER BY order_hour;

-- C3: Delivery performance by cluster

SELECT
    c.cluster_name,
    c.city,
    COUNT(o.order_id) AS orders,
    ROUND(100.0 * SUM(o.within_10_min) / COUNT(*), 1) AS compliance_pct,
    ROUND(AVG(o.delivery_minutes), 2) AS avg_delivery_minutes
FROM orders AS o
JOIN dark_stores AS ds
    ON o.store_id = ds.store_id
JOIN clusters AS c
    ON ds.cluster_id = c.cluster_id
GROUP BY c.cluster_name, c.city
ORDER BY compliance_pct ASC;

-- C4: Delivery performance by category

SELECT
    cat.category_name,
    COUNT(o.order_id) AS orders,
    ROUND(100.0 * SUM(o.within_10_min) / COUNT(*) , 1) AS compliance_pct,
    ROUND(AVG(o.delivery_minutes), 2) AS avg_delivery_minutes
FROM orders AS o
JOIN categories AS cat
    ON o.category_id = cat.category_id
GROUP BY cat.category_name
ORDER BY compliance_pct ASC;

-- C5: Three worst bottleneck patterns

WITH cell_stats AS (
    SELECT
        c.cluster_name,
        o.day_part,
        COUNT(*) AS orders,
        ROUND(100.0 * SUM(o.within_10_min) / COUNT(*), 1) AS compliance_pct
    FROM orders AS o
    JOIN dark_stores AS ds
        ON o.store_id = ds.store_id
    JOIN clusters AS c
        ON ds.cluster_id = c.cluster_id
    GROUP BY c.cluster_name, o.day_part
    HAVING COUNT(*) >= 100
),
ranked_cells AS (
    SELECT
        cluster_name,
        day_part,
        orders,
        compliance_pct,
        RANK() OVER (ORDER BY compliance_pct ASC) AS rnk
    FROM cell_stats
)
SELECT
    cluster_name,
    day_part,
    orders,
    compliance_pct,
    rnk
FROM ranked_cells
WHERE rnk <= 3
ORDER BY rnk;

-- C6: Worst cluster in each city

WITH cluster_stats AS (
    SELECT
        c.city,
        c.cluster_name,
        COUNT(*) AS orders,
        ROUND(
            100.0 * SUM(o.within_10_min) / COUNT(*), 1
        ) AS compliance_pct
    FROM orders AS o
    JOIN dark_stores AS ds
        ON o.store_id = ds.store_id
    JOIN clusters AS c
        ON ds.cluster_id = c.cluster_id
    GROUP BY c.city, c.cluster_name
),
ranked_clusters AS (
    SELECT
        city,
        cluster_name,
        orders,
        compliance_pct,
        RANK() OVER (
            PARTITION BY city
            ORDER BY compliance_pct ASC
        ) AS rnk
    FROM cluster_stats
)
SELECT
    city,
    cluster_name,
    orders,
    compliance_pct
FROM ranked_clusters
WHERE rnk = 1
ORDER BY city;

-- C7: Stores far below network compliance

WITH store_stats AS (
    SELECT
        ds.store_id,
        ds.store_name,
        COUNT(*) AS orders,
        ROUND(
            100.0 * SUM(o.within_10_min) / COUNT(*), 1
        ) AS compliance_pct
    FROM orders AS o
    JOIN dark_stores AS ds
        ON o.store_id = ds.store_id
    GROUP BY ds.store_id, ds.store_name
)
SELECT
    store_id,
    store_name,
    orders,
    compliance_pct
FROM store_stats
WHERE compliance_pct < (
    SELECT
        100.0 * SUM(within_10_min) / COUNT(*) - 20
    FROM orders
)
ORDER BY compliance_pct ASC;
-- C8: Weekly delivery trend by city

SELECT
    c.city,
    o.order_week,
    COUNT(*) AS orders,
    ROUND(100.0 * SUM(o.within_10_min) / COUNT(*), 1) AS compliance_pct
FROM orders AS o
JOIN dark_stores AS ds
    ON o.store_id = ds.store_id
JOIN clusters AS c
    ON ds.cluster_id = c.cluster_id
GROUP BY c.city, o.order_week
ORDER BY c.city, o.order_week;
-- C9: Top three cells by late orders

SELECT
    c.cluster_name,
    o.day_part,
    COUNT(*) AS late_orders,
    SUM(o.order_value_inr) AS late_order_value_inr
FROM orders AS o
JOIN dark_stores AS ds
    ON o.store_id = ds.store_id
JOIN clusters AS c
    ON ds.cluster_id = c.cluster_id
WHERE o.delivery_minutes > 10
GROUP BY c.cluster_name, o.day_part
ORDER BY late_orders DESC
LIMIT 3;

-- C9b: Total late orders

SELECT COUNT(*) AS total_late_orders
FROM orders
WHERE delivery_minutes > 10;
-- C10(a): Column selectivity

SELECT
    'order_id' AS column_name,
    COUNT(*) AS total_rows,
    COUNT(DISTINCT order_id) AS distinct_values,
    ROUND(COUNT(DISTINCT order_id) / COUNT(*), 4) AS selectivity
FROM orders

UNION ALL

SELECT
    'store_id',
    COUNT(*),
    COUNT(DISTINCT store_id),
    ROUND(COUNT(DISTINCT store_id) / COUNT(*), 4)
FROM orders

UNION ALL

SELECT
    'category_id',
    COUNT(*),
    COUNT(DISTINCT category_id),
    ROUND(COUNT(DISTINCT category_id) / COUNT(*), 4)
FROM orders

UNION ALL

SELECT
    'order_hour',
    COUNT(*),
    COUNT(DISTINCT order_hour),
    ROUND(COUNT(DISTINCT order_hour) / COUNT(*), 4)
FROM orders

UNION ALL

SELECT
    'day_part',
    COUNT(*),
    COUNT(DISTINCT day_part),
    ROUND(COUNT(DISTINCT day_part) / COUNT(*), 4)
FROM orders;
-- C10(b): Create composite index

CREATE INDEX idx_orders_store_hour
ON orders (store_id, order_hour);

SHOW INDEX FROM orders;
-- C10(c): Composite index explanation

-- 1. WHERE store_id = 5
-- YES. Uses the first column of the index.

-- 2. WHERE store_id = 5 AND order_hour = 19
-- YES. Uses both columns of the index.

-- 3. WHERE order_hour = 19
-- NO. Cannot efficiently use this composite index
-- because the leading column store_id is missing.
-- D1-H2: Fresh Produce vs other orders outside Koramangala-HSR Afternoon

SELECT
    CASE
        WHEN cat.category_name = 'Fresh Produce'
        THEN 'Fresh Produce'
        ELSE 'All other categories'
    END AS order_group,
    COUNT(*) AS orders,
    ROUND(
        100.0 * SUM(o.within_10_min) / COUNT(*), 1
    ) AS compliance_pct
FROM orders AS o
JOIN dark_stores AS ds
    ON o.store_id = ds.store_id
JOIN clusters AS c
    ON ds.cluster_id = c.cluster_id
JOIN categories AS cat
    ON o.category_id = cat.category_id
WHERE NOT (
    c.cluster_name = 'Koramangala-HSR'
    AND o.day_part = 'Afternoon'
)
GROUP BY order_group
ORDER BY order_group;