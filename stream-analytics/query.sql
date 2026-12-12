-- Queries

SELECT System.Timestamp() AS windowEnd, deviceType, COUNT(*) AS eventCount
INTO [device-tracking]
FROM [clickstream] TIMESTAMP BY timestamp
GROUP BY deviceType, TumblingWindow(second, 10);


SELECT System.Timestamp() AS windowEnd, COUNT(*) AS eventCount
INTO [alert-tracking]
FROM [clickstream] TIMESTAMP BY timestamp
WHERE event_type = 'product_click'
GROUP BY SlidingWindow(second, 10)
HAVING COUNT(*) >= 3;


SELECT *
INTO [shop-events]
FROM [clickstream] TIMESTAMP BY timestamp;

-- Results
-- Device Traffic

{"windowEnd":"2026-11-20T09:00:10.0000000Z","deviceType":"mobile","eventCount":2},
{"windowEnd":"2026-11-20T09:00:10.0000000Z","deviceType":"desktop","eventCount":2},
{"windowEnd":"2026-11-20T09:00:20.0000000Z","deviceType":"mobile","eventCount":1},
{"windowEnd":"2026-11-20T09:00:20.0000000Z","deviceType":"desktop","eventCount":1},
{"windowEnd":"2026-11-20T09:00:30.0000000Z","deviceType":"mobile","eventCount":1}

-- Spike Alerts

{"windowEnd":"2026-11-20T09:00:12.0000000Z","eventCount":3}

-- Shop Events

{"timestamp":"2026-11-20T09:00:02.0000000Z","event_type":"page_view","page":"/","product_id":null,"user_id":"u_desktop","session_id":"s_desktop","schema_version":1,"event_id":"e01","sequence":1,"stage":"shopping","cart_items":[],"cart_total_cents":0,"item_count":0,"currency":"CAD","deviceType":"desktop","browser":"Chrome","os":"Windows"},
{"timestamp":"2026-11-20T09:00:06.0000000Z","event_type":"page_view","page":"/","product_id":null,"user_id":"u_mobile","session_id":"s_mobile","schema_version":1,"event_id":"e02","sequence":1,"stage":"shopping","cart_items":[],"cart_total_cents":0,"item_count":0,"currency":"CAD","deviceType":"mobile","browser":"Safari","os":"iOS"},
{"timestamp":"2026-11-20T09:00:08.0000000Z","event_type":"product_click","page":"/","product_id":"p_shoe_01","user_id":"u_mobile","session_id":"s_mobile","product_name":"Trail Runners","schema_version":1,"event_id":"e03","sequence":2,"stage":"shopping","cart_items":[],"cart_total_cents":0,"item_count":0,"currency":"CAD","deviceType":"mobile","browser":"Safari","os":"iOS"},
{"timestamp":"2026-11-20T09:00:09.0000000Z","event_type":"product_click","page":"/","product_id":"p_laptop_02","user_id":"u_desktop","session_id":"s_desktop","product_name":"UltraBook Pro","schema_version":1,"event_id":"e04","sequence":2,"stage":"shopping","cart_items":[],"cart_total_cents":0,"item_count":0,"currency":"CAD","deviceType":"desktop","browser":"Chrome","os":"Windows"},
{"timestamp":"2026-11-20T09:00:12.0000000Z","event_type":"product_click","page":"/","product_id":"p_watch_03","user_id":"u_mobile","session_id":"s_mobile","product_name":"SmartWatch X","schema_version":1,"event_id":"e05","sequence":3,"stage":"shopping","cart_items":[],"cart_total_cents":0,"item_count":0,"currency":"CAD","deviceType":"mobile","browser":"Safari","os":"iOS"},
{"timestamp":"2026-11-20T09:00:16.0000000Z","event_type":"add_to_cart","page":"/","product_id":"p_laptop_02","user_id":"u_desktop","session_id":"s_desktop","product_name":"UltraBook Pro","schema_version":1,"event_id":"e06","sequence":3,"stage":"shopping","cart_items":[{"product_id":"p_laptop_02","name":"UltraBook Pro","quantity":1,"unit_price_cents":99900,"line_total_cents":99900}],"cart_total_cents":99900,"item_count":1,"currency":"CAD","deviceType":"desktop","browser":"Chrome","os":"Windows"},
{"timestamp":"2026-11-20T09:00:24.0000000Z","event_type":"product_click","page":"/","product_id":"p_camera_04","user_id":"u_mobile","session_id":"s_mobile","product_name":"Pocket Camera","schema_version":1,"event_id":"e07","sequence":4,"stage":"shopping","cart_items":[],"cart_total_cents":0,"item_count":0,"currency":"CAD","deviceType":"mobile","browser":"Safari","os":"iOS"}