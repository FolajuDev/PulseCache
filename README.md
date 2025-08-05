# PulseCache

A high-performance data caching layer for the ChainPulse blockchain data ingestion pipeline. PulseCache provides efficient data storage and retrieval with TTL-based expiration, access control, and comprehensive analytics.

## Overview

PulseCache is designed as a subsidiary contract to ChainPulse, offering fast data access and reduced blockchain queries through intelligent caching mechanisms. The contract implements enterprise-grade caching features including automatic expiration, access control, and detailed performance monitoring.

## Features

### Core Functionality
- **TTL-based Caching**: Configurable time-to-live for all cached entries (1 minute to 24 hours)
- **Automatic Expiration**: Self-cleaning cache with automatic removal of stale data
- **Access Control**: Multi-level authorization system with contract owner and cache managers
- **Data Integrity**: Built-in validation and error handling for all operations
- **Event Logging**: Comprehensive event emission for monitoring and debugging

### Performance & Analytics
- **Real-time Statistics**: Live tracking of cache hits, misses, and writes
- **Daily Analytics**: Historical performance data with date-based aggregation
- **Health Monitoring**: Cache utilization and performance health scoring
- **Hit Ratio Tracking**: Automatic calculation of cache efficiency metrics

### Management Features
- **Flexible Access Control**: Configurable cache managers with custom permissions
- **Cache Administration**: Enable/disable cache operations and emergency flush
- **ChainPulse Integration**: Direct integration hooks with the main data pipeline
- **Cleanup Operations**: Manual and automatic cleanup of expired entries

## Contract Architecture

### Data Structures

**Cache Entries**
```clarity
{
  value: (buff 1024),           // Cached data payload
  created-at: uint,             // Block height when created
  expires-at: uint,             // Block height when expires
  access-count: uint,           // Number of times accessed
  last-accessed: uint,          // Last access block height
  source-feed: (string-ascii 64), // Origin feed identifier
  data-size: uint,              // Size of cached data
  is-pinned: bool               // Protected from eviction
}
```

**Cache Managers**
```clarity
{
  is-authorized: bool,          // Authorization status
  added-at: uint,               // When manager was added
  permissions: (string-ascii 64) // Permission string
}
```

### Constants
- **Maximum Cache Entries**: 1,000 entries
- **Default TTL**: 1 hour (3,600 seconds)
- **Minimum TTL**: 1 minute (60 seconds)
- **Maximum TTL**: 24 hours (86,400 seconds)

## API Reference

### Core Cache Operations

#### cache-put
Store data in the cache with specified TTL.

```clarity
(cache-put 
  (cache-key (string-ascii 128))
  (value (buff 1024))
  (ttl uint)
  (source-feed (string-ascii 64))
  (is-pinned bool)
) -> (response (string-ascii 128) uint)
```

**Parameters:**
- `cache-key`: Unique identifier for the cached data
- `value`: Data to be cached (up to 1024 bytes)
- `ttl`: Time-to-live in blocks
- `source-feed`: Identifier of the data source
- `is-pinned`: Whether entry should resist eviction

#### cache-get
Retrieve data from the cache.

```clarity
(cache-get (cache-key (string-ascii 128))) -> (response cache-entry uint)
```

**Parameters:**
- `cache-key`: Key of the data to retrieve

**Returns:** Complete cache entry with metadata or error if not found/expired.

#### cache-delete
Remove a specific entry from the cache.

```clarity
(cache-delete (cache-key (string-ascii 128))) -> (response bool uint)
```

#### cache-exists
Check if a key exists and is not expired.

```clarity
(cache-exists (cache-key (string-ascii 128))) -> (response bool uint)
```

### Management Functions

#### add-cache-manager
Grant cache management permissions to a principal.

```clarity
(add-cache-manager 
  (manager principal)
  (permissions (string-ascii 64))
) -> (response bool uint)
```

**Requires:** Contract owner authorization

#### remove-cache-manager
Revoke cache management permissions.

```clarity
(remove-cache-manager (manager principal)) -> (response bool uint)
```

#### set-chainpulse-contract
Link PulseCache to the main ChainPulse contract.

```clarity
(set-chainpulse-contract (contract-principal principal)) -> (response bool uint)
```

### Analytics Functions

#### get-cache-stats
Retrieve comprehensive cache performance statistics.

```clarity
(get-cache-stats) -> cache-statistics
```

**Returns:**
```clarity
{
  current-size: uint,        // Current number of entries
  max-size: uint,           // Maximum capacity
  total-hits: uint,         // Lifetime cache hits
  total-misses: uint,       // Lifetime cache misses
  total-writes: uint,       // Lifetime cache writes
  hit-ratio: uint,          // Hit ratio percentage
  cache-enabled: bool,      // Cache operational status
  utilization: uint         // Cache utilization percentage
}
```

#### get-daily-stats
Get performance statistics for a specific date.

```clarity
(get-daily-stats (date uint)) -> (optional daily-statistics)
```

#### get-cache-health
Comprehensive health check of the cache system.

```clarity
(get-cache-health) -> (response health-report uint)
```

**Returns:**
```clarity
{
  status: (string-ascii 16),           // "enabled" or "disabled"
  utilization-percent: uint,           // Cache capacity usage
  hit-ratio-percent: uint,            // Cache efficiency
  total-entries: uint,                // Current entry count
  health-score: (string-ascii 32)     // "healthy" or "needs-attention"
}
```

### Administrative Functions

#### enable-cache / disable-cache
Control cache operational status.

```clarity
(enable-cache) -> (response bool uint)
(disable-cache) -> (response bool uint)
```

#### flush-cache
Emergency cache clearing operation.

```clarity
(flush-cache) -> (response bool uint)
```

**Warning:** This operation clears all cached data and cannot be undone.

#### cleanup-expired-entries
Manual cleanup of expired cache entries.

```clarity
(cleanup-expired-entries (max-cleanup uint)) -> (response uint uint)
```

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| 200 | ERR_UNAUTHORIZED | Insufficient permissions for operation |
| 201 | ERR_CACHE_MISS | Requested cache key not found |
| 202 | ERR_CACHE_FULL | Cache at maximum capacity |
| 203 | ERR_INVALID_TTL | TTL outside valid range |
| 204 | ERR_INVALID_KEY | Invalid or empty cache key |
| 205 | ERR_CACHE_DISABLED | Cache operations are disabled |
| 206 | ERR_INVALID_SIZE | Data size exceeds limits |

## Usage Examples

### Basic Caching Operations

```clarity
;; Store price data with 1-hour TTL
(contract-call? .pulsecache cache-put 
  "btc-usd-price" 
  0x4844000000000000  ;; $68,000 in hex
  u3600               ;; 1 hour TTL
  "coinbase-feed" 
  false)

;; Retrieve cached price
(contract-call? .pulsecache cache-get "btc-usd-price")

;; Check if data exists
(contract-call? .pulsecache cache-exists "btc-usd-price")
```

### Cache Management

```clarity
;; Add a cache manager with read/write permissions
(contract-call? .pulsecache add-cache-manager 
  'SP1234567890ABCDEF.data-manager
  "read,write,delete")

;; Link to ChainPulse contract
(contract-call? .pulsecache set-chainpulse-contract 
  'SP1234567890ABCDEF.chainpulse)

;; Check cache performance
(contract-call? .pulsecache get-cache-stats)
```

### Monitoring and Analytics

```clarity
;; Get today's statistics
(contract-call? .pulsecache get-daily-stats u12345)

;; Perform health check
(contract-call? .pulsecache get-cache-health)

;; Manual cleanup
(contract-call? .pulsecache cleanup-expired-entries u50)
```

## Integration with ChainPulse

PulseCache is designed to seamlessly integrate with the ChainPulse data ingestion pipeline:

1. **Automatic Feed Caching**: Cache frequently requested feed data to reduce blockchain queries
2. **Source Attribution**: Track the origin of cached data through source-feed linking
3. **Event Synchronization**: Emit events that can be monitored by ChainPulse
4. **Access Control Integration**: Leverage ChainPulse authorization for cache management

### Recommended Integration Pattern

```clarity
;; In your application contract
(define-private (get-feed-data-cached (feed-id (string-ascii 64)))
  (match (contract-call? .pulsecache cache-get feed-id)
    cached-data (ok cached-data)
    cache-miss-error
    ;; Fallback to ChainPulse on cache miss
    (match (contract-call? .chainpulse get-feed-data feed-id)
      fresh-data 
      (begin
        ;; Cache the fresh data
        (contract-call? .pulsecache cache-put 
          feed-id 
          (get value fresh-data)
          u3600  ;; 1 hour cache
          feed-id
          false)
        (ok fresh-data)
      )
      fetch-error fetch-error
    )
  )
)
```

## Performance Considerations

### Optimal Cache Usage
- **TTL Selection**: Use shorter TTLs for frequently changing data, longer TTLs for stable data
- **Key Design**: Use consistent, descriptive naming conventions for cache keys
- **Data Size**: Keep cached payloads under 1KB for optimal performance
- **Pinned Entries**: Use sparingly for critical data that must remain cached

### Monitoring Best Practices
- **Hit Ratio**: Target >70% hit ratio for optimal performance
- **Utilization**: Keep cache utilization below 90% to avoid frequent evictions
- **Daily Analytics**: Regular review of daily statistics for capacity planning
- **Health Checks**: Automated monitoring of cache health status

## Security Considerations

### Access Control
- Contract owner has complete administrative control
- Cache managers should be granted minimal necessary permissions
- Regular audit of authorized managers and their permissions

### Data Protection
- Cached data is stored on-chain and is publicly readable
- Sensitive data should be encrypted before caching
- TTL should be set appropriately for data sensitivity levels

### Operational Security
- Cache flush operations are irreversible
- Disable cache during maintenance or security incidents
- Monitor cache events for unusual access patterns

## Contract Deployment

Deploy PulseCache as a separate contract that can be referenced by ChainPulse and other applications:

```clarity
;; Deploy with Clarinet
clarinet deployments apply --network testnet

;; Or deploy manually
stx deploy_contract pulsecache pulsecache.clar --network testnet
```

After deployment, configure the cache by adding authorized managers and linking to ChainPulse:

```clarity
;; Initial configuration
(contract-call? .pulsecache add-cache-manager 'SP....chainpulse "read,write")
(contract-call? .pulsecache set-chainpulse-contract 'SP....chainpulse)
```
