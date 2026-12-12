# Rideau Canal Monitoring

This is a repurposed repo from assignment 2 of CST 8916 for the Rideau Canal Sensor final project
 
## Architecture Diagram

```mermaid
flowchart TD
    A["Storefront<br/>Product view, cart, checkout, purchase"]
    B["Flask Producer<br/>Validate event, assign timestamp<br/>Enrich deviceType, browser, os"]

    A -->|POST /track| B
    B -->|Publish JSON event| C

    subgraph EH["Azure Event Hubs Namespace - Basic Tier"]
        C["Event Hub: clickstream<br/>2 partitions<br/>Partition key: user_id"]
        D["Event Hub: shop-events<br/>2 partitions<br/>Partition key: user_id"]
    end

    C -->|Consumer group: $Default| E

    subgraph SA["Azure Stream Analytics Job"]
        E["Input alias: clickstream"]

        E --> F["Pass-through<br/>SELECT *"]
        E --> G["Device Tracking<br/>10-second Tumbling Window"]
        E --> H["Spike Detection<br/>10-second Sliding Window<br/>3 or more product clicks"]
    end

    F -->|Output: shop-events| D

    subgraph BS["Azure Blob Storage"]
        I["Private container: analytics-output"]
        J["traffic/"]
        K["alerts/"]

        I --- J
        I --- K
    end

    G -->|Output: device-tracking| J
    H -->|Output: alert-tracking| K

    subgraph FL["Azure App Service - Flask Backend"]
        L["Flask Consumer<br/>In-memory event buffer"]
        M["analytics.py<br/>Read line-separated JSON"]

        N["/api/events"]
        O["/api/traffic"]
        P["/api/alerts"]

        L --> N
        M --> O
        M --> P
    end

    D -->|Consumer group: $Default| L
    J -->|Read traffic blobs| M
    K -->|Read alert blobs| M

    subgraph DASH["Dashboard - /dashboard"]
        Q["Recent-event Feed"]
        R["Device Traffic View"]
        S["Recent Spike Alerts and KPI"]
    end

    N -->|Refresh every 2 seconds| Q
    O -->|Refresh every 15 seconds| R
    P -->|Refresh every 15 seconds| S

    classDef eventhub fill:#0078d4,stroke:#005a9e,color:#fff
    classDef analytics fill:#107c10,stroke:#075c07,color:#fff
    classDef storage fill:#8661c5,stroke:#60429a,color:#fff
    classDef flask fill:#37474f,stroke:#263238,color:#fff
    classDef dashboard fill:#172329,stroke:#a0d5bc,color:#e6edef

    class C,D eventhub
    class E,F,G,H analytics
    class I,J,K storage
    class B,L,M,N,O,P flask
    class Q,R,S dashboard
```

As data is sent from Flask and consumed by `clickstream` it is then sent to the Log Analytics. There the queries are preformed and appropriate outputs are sent to:

- `alert-tracking` is sent to `analytics-log/alerts` Storage Blob
- `device-tracking` is sent to `analytics-log/traffic` Storage Blob
- `shop-events` is sent to `shop-events` Event Hub

The Flask the consumes all events from `shop-events` Event Hub every 3 seconds and accesses the Storage Blob every 15 seconds to get updates on device and traffic spike alerts.

## Architecture Decisions

### Enrichment Method

Through my research I decided that applying the enrichment after the event was validated. This allows the time assigned by the server to apply the timestamp at the time of the event and not when it is received. By using the header sent from User-Agent, we are able to capture all event types without needing to apply logic in multiple locations or change the front end code.

### Window Choices

The windows chosen were derived from the managers requests. By using `TumblingWindow` that uses consecutive time windows for the device tracking, solid blocks of time are present and no repeat events are shown. For the case of spike alerts, measuring these windows strictly would mean a spike alert could be disperesed over two time windows and be missed. To solve this, a `SlidingWindow` that continually tracks and add events was required as it keeps the windows rolling. These windows were also stipulated by the manager requests and both the fixed `TumblingWindow` and the rolling `SlidingWindow` are set to every 10 seconds.

### Route from Stream Analytics to Flask

For the device traffic and spike alerts, I chose to send those events to an Azure Storage Blob. This allows for persistent storage that is easy to access. Both events are stored in the blob storage with outputs that store them in different files within `analytics-output`. This makes it so that Flask can have a single function using a variable defined by the route to access the correct data. As this data is not specifically requested to be a live stream, the dashboard sends requests only every 15 seconds, to keep polling of the Storage Blob low and reduce costs.

Because I was trying to keep use of my educational fund low, I stuck with the Basic tier of Event Hubs meaning only one consumer group was supported per hub. To handle this, I implimented a second event hub, `shop-events` which was kept in the same namespace as `clickstream`. `clickstream` would collect the data from Flask and pass it to the Analytics Job which ran queries for device traffic, spike alerts and one query that collected all events. These were sent to various outputs: `device-traffic` is sent to `analytics-data/traffic/`, `alert-traffic` is sent to `analytics-data/alerts/` and all events are sent through to `shop-events` which is then sent to the Flask consumer. 

## Reproduction Steps

### Step 1: Fork and Clone the Repository

- Fork this repository to your personal GitHub
- Clone the forked repository to your local machine
- Remove any GitHub Action workflows that might have been copied with the repository

### Step 2: Create Azure Resouces

### 2.1: Resource Group

1. Login to Azure Portal
2. Search for **resource groups** and select **create**
3. Apply the following settings:

| Setting | Value |
| --- | --- |
| Subscription name | `YOUR_SUBSCRIPTION` |
| Resource Group Name | `rg-cst8916` |
| Location | Belgium Central* |
*Please use region that your subscription will be ablke to deploy resources to

4. Select **Review + create**, then **create**

### 2.2: Namespace 

1. Search for **Event Hubs** and select **create**
2. Apply the following settings:

| Setting | Value |
| --- | --- |
| Resource Group | `rg-cst8916` |
| Namespace name | `shopstream-yourname` (replace `yourname`; must be globally unique) |
| Location | Same region as Resource Group |
| Pricing Tier | **Basic** |
| Throughput units, if shown | **1** |

3. Select **Review + create**, then **Create**. When deployment finishes, select **Go to resource**.


### 2.3: Event hubs

1. Inside Namespace, select **Event Hub** and **create**

| Setting | Value |
| --- | --- |
| Name | `clickstream` |
| Partition count | **2** |
| Message retention | **1 day** (24 hours) |

2. Create a **second** **Event Hub**

| Setting | Value |
| --- | --- |
| Name | `shop-events` |
| Partition count | **2** |
| Message retention | **1 day** (24 hours) |

The first hub will be used to consume data from Flask, the second will be used to send data to the Flask consumer

3. Open the **namespace's** **Shared access policies** page.
4. Select **+ Add** and use the following settings:

| Setting | Value |
| --- | --- |
| Name | `clickstream-lab` |
| Read | [x] |
| Listen | [x] |
| Manage | [ ] |

5. Save the policy, open it, and copy the **Connection string–primary key** value. Copy the connection string, not just the key.

This key is a secret that will be used to access and send events from this hub. Store somewhere safe to later impliment in other resources.

### 2.4: Storage Account

1. Search for **Storage accounts** and select **create**
2. Apply the following settings:

| Setting | Value |
| --- | --- |
| Subscription | `YOUR_SUBSCRIPTION` |
| Resource Group | `rg-cst8916` |
| Storage account name | `YOUR_STORAGE_ACCOUNT_NAME` |
| Region | Same region as Resource Group |
| Redundancy | Locally-redundant storage (LRS) |

*Leave the remaining settings as default and ensure that storage account key access is enabled.

3. Select **Review + create**, then **Create**. When deployment finishes, select Go to resource.

5. Under **Data storage**, select **Containers** and select **+ Container**
6. Apply the following settings:

| Setting | Value |
| --- | --- |
| Name | `analytics-output` |
| Anonymous access level | **Private (no anonymous access)** |

7. Select **Create**
8. Navigate to **Security + networking → Access keys**
9. Copy the **Connection string** from key1 and store somewhere safe to later implement in the Web App.

This container will be used to store the results of the device tracking and spike alert queries. Both outputs will use the same container with different paths to separate the data.

### 2.5: Stream Analytics Job

1. Search for **Stream Analytics jobs** and select **create**
2. Apply the following settings:

| Setting | Value |
| --- | --- |
| Subscription | `YOUR_SUBSCRIPTION` |
| Resource Group | `rg-cst8916` |
| Name | `YOUR_STREAM_ANALYTICS_JOB_NAME` |
| Region | Same region as Resource Group |
| Hosting environment | **Cloud** |
| Streaming units | **Lowest available** |

3. Select **Review + create**, then **Create**. When deployment finishes, select **Go to resource**.

### 2.6: Stream Analytics Input

1. Inside the Stream Analytics job, navigate to **Job topology → Inputs**
2. Select **+ Add stream input** and select **Event Hub**
3. Apply the following settings:

| Setting | Value |
| --- | --- |
| Input alias | `clickstream` |
| Subscription | `YOUR_SUBSCRIPTION` |
| Event Hub namespace | `shopstream-yourname` |
| Event Hub name | `clickstream` |
| Event Hub consumer group | `$Default` |
| Authentication mode | **Connection string** |
| Event Hub policy name | `clickstream-lab` |
| Event serialization format | **JSON** |
| Encoding | **UTF-8** |
| Partition key, if shown | Leave blank |

4. Select **Save** and ensure that the connection test is successful.

This input will allow Stream Analytics to read all events being published by the Flask producer.

### 2.7: Stream Analytics Device Tracking Output

1. Inside the Stream Analytics job, navigate to **Job topology → Outputs**
2. Select **+ Add output** and select **Blob storage/ADLS Gen2**
3. Apply the following settings:

| Setting | Value |
| --- | --- |
| Output alias | `device-tracking` |
| Subscription | `YOUR_SUBSCRIPTION` |
| Storage account | `YOUR_STORAGE_ACCOUNT_NAME` |
| Container | `analytics-output` |
| Authentication mode | **Connection string** |
| Path pattern | `traffic/{date}` |
| Date format | `YYYY/MM/DD` |
| Event serialization format | **JSON** |
| Format | **Line separated** |
| Encoding | **UTF-8** |

4. Select **Save** and ensure that the connection test is successful.

The traffic path will be used by the Flask application to retrieve the results of the device tracking query.

### 2.8: Stream Analytics Alert Tracking Output

1. Navigate to **Job topology → Outputs**
2. Select **+ Add output** and select **Blob storage/ADLS Gen2**
3. Apply the following settings:

| Setting | Value |
| --- | --- |
| Output alias | `alert-tracking` |
| Subscription | `YOUR_SUBSCRIPTION` |
| Storage account | `YOUR_STORAGE_ACCOUNT_NAME` |
| Container | `analytics-output` |
| Authentication mode | **Connection string** |
| Path pattern | `alerts/{date}` |
| Date format | `YYYY/MM/DD` |
| Event serialization format | **JSON** |
| Format | **Line separated** |
| Encoding | **UTF-8** |

4. Select **Save** and ensure that the connection test is successful.

The alerts path will be used by the Flask application to retrieve the results of the spike alert query.

### 2.9: Stream Analytics Pass-through Output

1. Navigate to **Job topology → Outputs**
2. Select **+ Add output** and select **Event Hub**
3. Apply the following settings:

| Setting | Value |
| --- | --- |
| Output alias | `shop-events` |
| Subscription | `YOUR_SUBSCRIPTION` |
| Event Hub namespace | `shopstream-yourname` |
| Event Hub name | `shop-events` |
| Authentication mode | **Connection string** |
| Event Hub policy name | `clickstream-lab` |
| Partition key column | `user_id` |
| Event serialization format | **JSON** |
| Format | **Line separated** |
| Encoding | **UTF-8** |
| Property columns | Leave blank |

4. Select **Save** and ensure that the connection test is successful.

This output will pass the original events from the first Event Hub to the second Event Hub. As the Basic tier only allows one consumer group per Event Hub, this will allow both Stream Analytics and the Flask consumer to read the events independently.

### 2.10: Stream Analytics Queries

1. Inside the Stream Analytics job, navigate to **Job topology → Query**
2. Remove the default query and enter the following queries:

```sql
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
```

3. Select **Save query**
4. Select the `clickstream` input and upload the ![shopstream-promotion.json](/shopstream-promotion.json) file as sample input.
5. Select **Test query** and inspect the results of each output.
6. Select each output individually and compare against analytics.sql to ![analytics.sql](/analytics.sql)

### 2.11: Web App

1. Search for **App Services** and select **Create → Web App**
2. Apply the following settings:

| Setting | Value |
| --- | --- |
| Subscription | `YOUR_SUBSCRIPTION` |
| Resource Group | `rg-cst8916` |
| Name | `YOUR_WEB_APP_NAME` (must be globally unique) |
| Publish | **Code** |
| Runtime stack | **Python 3.12** |
| Operating System | **Linux** |
| Region | Same region as Resource Group |
| App Service Plan | `YOUR_APP_SERVICE_PLAN` |
| Pricing plan | **Free F1**, if available, or lowest suitable plan |

3. Leave continuous deployment disabled for now as this will be configured later.
4. Select **Review + create**, then **Create**. When deployment finishes, select **Go to resource**.

### Step 3: Connect the Azure Resources to the Web App

### 3.1: Environment Variables

1. Inside the Web App, navigate to **Settings → Environment variables**
2. Under **App settings**, select **+ Add**
3. Add the following environment variables using the connection strings retrieved in steps 2.3 and 2.4:

| Name | Value |
| --- | --- |
| `EVENT_HUB_CONNECTION_STR` | `YOUR_EVENT_HUB_CONNECTION_STRING` |
| `EVENT_HUB_NAME` | `clickstream` |
| `CONSUMER_CONNECTION_STR` | `YOUR_EVENT_HUB_CONNECTION_STRING` |
| `CONSUMER_HUB_NAME` | `shop-events` |
| `AZURE_STORAGE_CONNECTION_STRING` | `YOUR_STORAGE_CONNECTION_STRING` |
| `ANALYTICS_CONTAINER` | `analytics-output` |

4. Select **Apply** after adding the environment variables and confirm the changes.

As the Event Hub connection string was created at the namespace level with both Send and Listen permissions, the same connection string can be used for the Flask producer and consumer. The hub names will be used to determine which Event Hub each will connect to.

The storage connection string will allow Flask to retrieve the results of both Stream Analytics queries from the private Blob container.

### 3.2: Web App Configuration

1. Inside the Web App, navigate to **Settings → Configuration**
2. Under **General settings** or **Stack settings**, apply the following startup command:

| Setting | Value |
| --- | --- |
| Startup command | `gunicorn --workers 1 --bind 0.0.0.0:8000 app:app` |

3. Select **Save** or **Apply**

### Step 4: Deployment

### 4.1: Prepare the Repository

1. Ensure that all files are present in the forked repository, including `requirements.txt`
2. Verify that the repository includes the updated Flask application, analytics logic, templates and static files.
3. Commit and push any local changes to the forked repository.
4. Ensure that no connection strings or access keys have been committed to the repository.

### 4.2: Connect GitHub to the Web App

1. Inside the Web App, navigate to **Deployment → Deployment Center**
2. Select **GitHub** as the source and authenticate with your GitHub account if required.
3. Apply the following settings:

| Setting | Value |
| --- | --- |
| Source | **GitHub** |
| Organization | `YOUR_GITHUB_USERNAME` |
| Repository | `YOUR_FORKED_REPOSITORY` |
| Branch | `YOUR_DEPLOYMENT_BRANCH` (typically `main`) |
| Build provider | **GitHub Actions** |
| Runtime stack, if shown | **Python** |
| Runtime version, if shown | **3.12** |
| Authentication type | **User-assigned identity**, if available |

4. If required, select or create a user-assigned identity for the deployment.
5. Select **Save**

This will generate a GitHub Actions workflow in the forked repository that will build and deploy the application to the Web App.

### 4.3: Verify Deployment

1. Navigate to the forked repository on GitHub
2. Select the **Actions** tab
3. Open the most recent workflow and ensure that both the build and deployment have completed successfully.
4. Return to the Azure Portal and navigate to the Web App's **Overview** page.
5. Ensure that the Web App is running.
6. Select the **Default domain** to open the deployed application.

### Step 5: Start Stream Analytics

1. Navigate to the Stream Analytics job in Azure Portal
2. Select **Overview**, then **Start**
3. Apply the following settings:

| Setting | Value |
| --- | --- |
| Job output start time | **Now** |

4. Select **Start** and ensure that the job reaches the **Running** state.

The Stream Analytics job will now consume events from `clickstream`, write the results of the device tracking and alert tracking queries to Blob Storage, and pass the original events to `shop-events`.

## Verify the Application

To verify the application, open the application at the URL provided by the Web App Service to open the store front. Click around, add products to your cart and complete a demo checkout. Then, either through a mobile emulator in your browser or on your mobile device, access the page and repeat the proccess. Once you have amassed an good amount of events go to the URL provided /dashboard. From here ytou will be able to see any events that have occured, sales, high-value carts, device traffic and traffic spike alerts. 

Traffic spike alerts require three `product_click` events to occur in the space of 10 seconds. If an traffic spike alert has not already been triggered, navigate back to the store front in a different page and click on the image of a product at least 3 times in a row. After a delay of ~15 seconds, the traffic alert should appear at the panel in the bottom.


## Acknowledgments

For this assignment I used ChatGPT to help with research and code implementation, the diagram was created with use of MermaidAI and I heavily borrowed from past labs for the instructions.

## Enhancements

After working on this assignment, I realize that I could have also included all shop events in the blob storage to make it persistent on restart 