-- One five-minute aggregate per location.
-- Keep output field names consistent with the Cosmos container and dashboard.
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
