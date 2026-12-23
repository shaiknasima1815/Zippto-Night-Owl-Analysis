-- Q1: Total Orders
SELECT COUNT(*) AS total_orders
FROM orders;


-- Q2: Total Delivered Orders
SELECT COUNT(*) AS total_delivered_orders
FROM clean_orders;


-- Q: Net GMV by City

SELECT
    o.city,
    ROUND(SUM(o.gmv) - COALESCE(SUM(r.refunded_gmv), 0), 2) AS net_gmv
FROM orders o
LEFT JOIN refunds r
ON o.order_id = r.original_order_id
GROUP BY o.city
ORDER BY net_gmv DESC;


-- Night Orders Percentage

SELECT
    COUNT(*) AS total_orders,
    SUM(CASE WHEN period = 'Night' THEN 1 ELSE 0 END) AS night_orders,
    ROUND(
        100.0 * SUM(CASE WHEN period = 'Night' THEN 1 ELSE 0 END)
        / COUNT(*), 2
    ) AS night_order_percentage
FROM orders;


-- Average Order Value by Period

SELECT
    period,
    ROUND(AVG(gmv), 2) AS average_order_value
FROM orders
GROUP BY period;


-- On-Time Delivery Percentage by Period

SELECT
    period,
    ROUND(
        100.0 * SUM(
            CASE
                WHEN delivered_minutes <= promised_minutes THEN 1
                ELSE 0
            END
        ) / COUNT(*), 2
    ) AS on_time_percentage
FROM orders
WHERE delivered_minutes IS NOT NULL
GROUP BY period;


-- Contribution Margin per Order by Period

SELECT
    o.period,
    ROUND(
        (
            SUM(
                0.22 * (o.gmv - o.discount)
                + o.delivery_fee
                - r.rider_cost_per_order
                - 7
            )
            -
            CASE
                WHEN o.period = 'Night'
                THEN 16 * 57 * 2300
                ELSE 0
            END
        ) / COUNT(*), 2
    ) AS contribution_margin_per_order
FROM orders o
JOIN rider_cost r
    ON o.hour = r.hour
GROUP BY o.period;


-- City-wise Night Contribution Margin

WITH city_cost AS (
    SELECT
        city,
        COUNT(*) * 57 * 2300 AS store_cost
    FROM stores
    WHERE night_enabled = 1
    GROUP BY city
),
night_orders AS (
    SELECT
        o.city,
        COUNT(*) AS total_orders,
        SUM(
            0.22 * (o.gmv - o.discount)
            + o.delivery_fee
            - r.rider_cost_per_order
            - 7
        ) AS base_contribution
    FROM orders o
    JOIN rider_cost r
        ON o.hour = r.hour
    WHERE o.period = 'Night'
    GROUP BY o.city
)
SELECT
    n.city,
    ROUND(
        (n.base_contribution - c.store_cost)
        / n.total_orders, 2
    ) AS contribution_margin_per_order
FROM night_orders n
JOIN city_cost c
    ON n.city = c.city
ORDER BY contribution_margin_per_order ASC;


-- Night Repeat Customer Rate

WITH customer_orders AS (
    SELECT
        customer_id,
        COUNT(*) AS night_orders
    FROM orders
    WHERE period = 'Night'
    GROUP BY customer_id
)
SELECT
    COUNT(*) AS night_customers,
    SUM(CASE WHEN night_orders >= 2 THEN 1 ELSE 0 END)
        AS repeat_customers,
    ROUND(
        100.0 * SUM(
            CASE WHEN night_orders >= 2 THEN 1 ELSE 0 END
        ) / COUNT(*), 2
    ) AS repeat_rate
FROM customer_orders;


-- 10. Refund Rate by Period

SELECT
    o.period,
    ROUND(SUM(r.refunded_gmv), 2) AS refunded_gmv,
    ROUND(SUM(o.gmv), 2) AS total_gmv,
    ROUND(
        100.0 * SUM(r.refunded_gmv) / SUM(o.gmv), 2
    ) AS refund_rate
FROM orders o
LEFT JOIN refunds r
    ON o.order_id = r.original_order_id
GROUP BY o.period;


-- 11. Duplicate Order Analysis

SELECT
    COUNT(*) AS raw_rows,
    COUNT(DISTINCT order_id) AS unique_orders,
    COUNT(*) - COUNT(DISTINCT order_id) AS duplicate_rows_removed
FROM raw_orders;


-- 12. UTC Timestamp Rows

SELECT
    COUNT(*) AS utc_timestamp_rows
FROM raw_orders
WHERE source_system = 'legacy_pos';


-- 13. Experiment Group Performance

WITH customer_nights AS (
    SELECT
        customer_id,
        COUNT(*) AS night_orders
    FROM orders
    WHERE period = 'Night'
    GROUP BY customer_id
),
group_results AS (
    SELECT
        e.experiment_group,
        COUNT(*) AS assigned_users,
        SUM(COALESCE(c.night_orders, 0)) AS total_night_orders,
        AVG(COALESCE(c.night_orders, 0)) AS avg_orders_per_user
    FROM experiment e
    LEFT JOIN customer_nights c
        ON e.customer_id = c.customer_id
    GROUP BY e.experiment_group
)
SELECT
    experiment_group,
    assigned_users,
    total_night_orders,
    ROUND(avg_orders_per_user, 3) AS avg_orders_per_user
FROM group_results;