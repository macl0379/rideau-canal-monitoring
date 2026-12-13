-- Stream Analytics Query
-- data is collected and aggregated over tumbling 5 minute window periods
-- each record is then compared against safety requiremnts before being stored in CosmosDB and Storage Blob
-- Stream Analytics Job setup to follow

WITH AggregatedReadings AS (
    SELECT
        location,
        System.Timestamp() AS timestamp,
        AVG(iceThickness) AS avgIceThickness,
        MIN(iceThickness) AS minIceThickness,
        MAX(iceThickness) AS maxIceThickness,
        AVG(surfaceTemperature) AS avgSurfaceTemperature,
        MIN(surfaceTemperature) AS minSurfaceTemperature,
        MAX(surfaceTemperature) AS maxSurfaceTemperature,
        MAX(snowAccumulation) AS maxSnowAccumulation,
        AVG(externalTemperature) AS avgExternalTemperature,
        COUNT(*) AS readingCount
    FROM [sensor-input] TIMESTAMP BY timestamp
    GROUP BY location, TumblingWindow(minute, 5)
),
ClassifiedReadings AS (
    SELECT
        CONCAT(location, '-', CAST(timestamp AS nvarchar(max))) AS id,
        location,
        timestamp,
        avgIceThickness,
        minIceThickness,
        maxIceThickness,
        avgSurfaceTemperature,
        minSurfaceTemperature,
        maxSurfaceTemperature,
        maxSnowAccumulation,
        avgExternalTemperature,
        readingCount,
        CASE
            WHEN minIceThickness >= 30
                AND maxSurfaceTemperature <= -2 THEN 'Safe'
            WHEN minIceThickness >= 25
                AND maxSurfaceTemperature <= 0 THEN 'Caution'
            ELSE 'Unsafe'
        END AS safetyStatus
    FROM AggregatedReadings
)
SELECT * INTO [cosmos-aggregations] FROM ClassifiedReadings
SELECT * INTO [blob-aggregations] FROM ClassifiedReadings;

-- Stream Analytics Job Setup

-- 1. INPUT CONFIGURATION

-- Navigate to Job topology > Inputs > Add stream input > IoT Hub.

-- Setting                     Value
-- ------------------------------------------------------------
-- Input alias                 sensor-input
-- Subscription                YOUR_SUBSCRIPTION
-- IoT Hub                     YOUR_IOT_HUB
-- Endpoint                    Messaging
-- Shared access policy        service
-- Consumer group              asa-consumer
-- Event serialization format  JSON
-- Encoding                    UTF-8
-- Compression                 None

-- Save the configuration and validate the connection.


-- 2. COSMOS DB OUTPUT CONFIGURATION

-- Navigate to Job topology > Outputs > Add > Cosmos DB.

-- Setting                     Value
-- ------------------------------------------------------------
-- Output alias                cosmos-aggregations
-- Subscription                YOUR_SUBSCRIPTION
-- Account                     YOUR_COSMOS_ACCOUNT
-- Authentication              Account key
-- Database                    RideauCanalDB
-- Container                   SensorAggregations
-- Document ID                 id

-- Ensure the Cosmos DB container uses /location as its
-- partition key.

-- Save the configuration and validate the connection.


-- 3. BLOB STORAGE OUTPUT CONFIGURATION

-- Navigate to Job topology > Outputs > Add > Blob Storage/ADLS Gen2.

-- Setting                     Value
-- ------------------------------------------------------------
-- Output alias                blob-aggregations
-- Subscription                YOUR_SUBSCRIPTION
-- Storage account             YOUR_STORAGE_ACCOUNT
-- Container                   historical-data
-- Authentication mode         Connection string
-- Path pattern                aggregations/{date}/{time}
-- Date format                 YYYY-MM-DD
-- Time format                 HH
-- Event serialization format  JSON
-- Encoding                    UTF-8
-- Format                      Line separated
-- Write mode                  Append

-- Save the configuration and validate the connection.

-- One five-minute aggregate per location.
-- Keep output field names consistent with the Cosmos container and dashboard.

-- 4. STREAM ANALYTICS JOB QUERY

-- Copy and paste the Query above into the Query editor once input and outputs have been configured.
-- Change alias for each if required.

