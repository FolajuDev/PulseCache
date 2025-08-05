;; PulseCache - High-performance data caching layer for ChainPulse
;; A simplified, robust caching system with TTL and access control

;; Contract constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_CACHE_MISS (err u201))
(define-constant ERR_CACHE_FULL (err u202))
(define-constant ERR_INVALID_TTL (err u203))
(define-constant ERR_INVALID_KEY (err u204))
(define-constant ERR_CACHE_DISABLED (err u205))
(define-constant ERR_INVALID_SIZE (err u206))

;; Cache configuration constants
(define-constant MAX_CACHE_ENTRIES u1000)
(define-constant DEFAULT_TTL u3600) ;; 1 hour in seconds
(define-constant MIN_TTL u60)       ;; 1 minute minimum
(define-constant MAX_TTL u86400)    ;; 24 hours maximum

;; Data structures
(define-map cache-entries
  { cache-key: (string-ascii 128) }
  {
    value: (buff 1024),
    created-at: uint,
    expires-at: uint,
    access-count: uint,
    last-accessed: uint,
    source-feed: (string-ascii 64),
    data-size: uint,
    is-pinned: bool
  }
)

(define-map cache-managers
  { manager: principal }
  {
    is-authorized: bool,
    added-at: uint,
    permissions: (string-ascii 64)
  }
)

;; Cache statistics
(define-map daily-stats
  { date: uint }
  {
    hits: uint,
    misses: uint,
    writes: uint,
    total-requests: uint
  }
)

;; Data variables
(define-data-var cache-enabled bool true)
(define-data-var current-cache-size uint u0)
(define-data-var total-hits uint u0)
(define-data-var total-misses uint u0)
(define-data-var total-writes uint u0)
(define-data-var chainpulse-contract (optional principal) none)

;; Events
(define-private (emit-cache-event (event-type (string-ascii 32)) (cache-key (string-ascii 128)) (user principal))
  (print {
    event: event-type,
    cache-key: cache-key,
    user: user,
    block-height: stacks-block-height
  })
)

;; Utility functions
(define-private (is-contract-owner (caller principal))
  (is-eq caller CONTRACT_OWNER)
)

(define-private (is-authorized-manager (caller principal))
  (match (map-get? cache-managers { manager: caller })
    manager-info (get is-authorized manager-info)
    false
  )
)

(define-private (can-access-cache (caller principal))
  (or (is-contract-owner caller) (is-authorized-manager caller))
)

(define-private (is-valid-ttl (ttl uint))
  (and (>= ttl MIN_TTL) (<= ttl MAX_TTL))
)

(define-private (is-expired (expires-at uint))
  (> stacks-block-height expires-at)
)

(define-private (calculate-expiry (ttl uint))
  (+ stacks-block-height ttl)
)

(define-private (get-current-date)
  (/ stacks-block-height u144) ;; Approximate blocks per day
)

(define-private (update-stats (is-hit bool) (is-write bool))
  (let ((today (get-current-date)))
    ;; Update global stats
    (if is-hit
      (var-set total-hits (+ (var-get total-hits) u1))
      (var-set total-misses (+ (var-get total-misses) u1))
    )
    
    (if is-write
      (var-set total-writes (+ (var-get total-writes) u1))
      true
    )
    
    ;; Update daily stats
    (match (map-get? daily-stats { date: today })
      existing-stats
      (map-set daily-stats
        { date: today }
        {
          hits: (if is-hit (+ (get hits existing-stats) u1) (get hits existing-stats)),
          misses: (if (not is-hit) (+ (get misses existing-stats) u1) (get misses existing-stats)),
          writes: (if is-write (+ (get writes existing-stats) u1) (get writes existing-stats)),
          total-requests: (+ (get total-requests existing-stats) u1)
        }
      )
      (map-set daily-stats
        { date: today }
        {
          hits: (if is-hit u1 u0),
          misses: (if (not is-hit) u1 u0),
          writes: (if is-write u1 u0),
          total-requests: u1
        }
      )
    )
  )
)

(define-private (make-space-if-needed)
  (if (>= (var-get current-cache-size) MAX_CACHE_ENTRIES)
    ;; Simple eviction: just indicate cache is full
    ;; In a full implementation, this would implement LRU eviction
    false
    true
  )
)

;; Public functions - Core Cache Operations
(define-public (cache-put 
  (cache-key (string-ascii 128))
  (value (buff 1024))
  (ttl uint)
  (source-feed (string-ascii 64))
  (is-pinned bool)
)
  (let ((caller tx-sender))
    (asserts! (var-get cache-enabled) ERR_CACHE_DISABLED)
    (asserts! (can-access-cache caller) ERR_UNAUTHORIZED)
    (asserts! (> (len cache-key) u0) ERR_INVALID_KEY)
    (asserts! (> (len value) u0) ERR_INVALID_SIZE)
    (asserts! (is-valid-ttl ttl) ERR_INVALID_TTL)
    
    (let ((is-update (is-some (map-get? cache-entries { cache-key: cache-key })))
          (expires-at (calculate-expiry ttl)))
      
      ;; Check if we need space for new entries
      (if (and (not is-update) (not (make-space-if-needed)))
        ERR_CACHE_FULL
        (begin
          ;; Store the cache entry
          (map-set cache-entries
            { cache-key: cache-key }
            {
              value: value,
              created-at: stacks-block-height,
              expires-at: expires-at,
              access-count: u0,
              last-accessed: stacks-block-height,
              source-feed: source-feed,
              data-size: (len value),
              is-pinned: is-pinned
            }
          )
          
          ;; Update cache size if it's a new entry
          (if (not is-update)
            (var-set current-cache-size (+ (var-get current-cache-size) u1))
            true
          )
          
          ;; Update statistics
          (update-stats false true)
          
          ;; Emit event
          (emit-cache-event "cache-write" cache-key caller)
          
          (ok cache-key)
        )
      )
    )
  )
)

(define-public (cache-get (cache-key (string-ascii 128)))
  (let ((caller tx-sender))
    (asserts! (var-get cache-enabled) ERR_CACHE_DISABLED)
    (asserts! (> (len cache-key) u0) ERR_INVALID_KEY)
    
    (match (map-get? cache-entries { cache-key: cache-key })
      entry-info
      (if (is-expired (get expires-at entry-info))
        (begin
          ;; Clean up expired entry
          (map-delete cache-entries { cache-key: cache-key })
          (var-set current-cache-size (- (var-get current-cache-size) u1))
          (update-stats false false)
          (emit-cache-event "cache-miss-expired" cache-key caller)
          ERR_CACHE_MISS
        )
        (begin
          ;; Update access statistics
          (map-set cache-entries
            { cache-key: cache-key }
            (merge entry-info {
              access-count: (+ (get access-count entry-info) u1),
              last-accessed: stacks-block-height
            })
          )
          
          ;; Update statistics
          (update-stats true false)
          
          ;; Emit event
          (emit-cache-event "cache-hit" cache-key caller)
          
          (ok entry-info)
        )
      )
      (begin
        ;; Cache miss
        (update-stats false false)
        (emit-cache-event "cache-miss" cache-key caller)
        ERR_CACHE_MISS
      )
    )
  )
)

(define-public (cache-delete (cache-key (string-ascii 128)))
  (let ((caller tx-sender))
    (asserts! (can-access-cache caller) ERR_UNAUTHORIZED)
    (asserts! (> (len cache-key) u0) ERR_INVALID_KEY)
    
    (match (map-get? cache-entries { cache-key: cache-key })
      entry-info
      (begin
        (map-delete cache-entries { cache-key: cache-key })
        (var-set current-cache-size (- (var-get current-cache-size) u1))
        (emit-cache-event "cache-delete" cache-key caller)
        (ok true)
      )
      ERR_CACHE_MISS
    )
  )
)

(define-public (cache-exists (cache-key (string-ascii 128)))
  (let ((caller tx-sender))
    (asserts! (> (len cache-key) u0) ERR_INVALID_KEY)
    
    (match (map-get? cache-entries { cache-key: cache-key })
      entry-info
      (ok (not (is-expired (get expires-at entry-info))))
      (ok false)
    )
  )
)

;; Public functions - Cache Management
(define-public (add-cache-manager (manager principal) (permissions (string-ascii 64)))
  (begin
    (asserts! (is-contract-owner tx-sender) ERR_UNAUTHORIZED)
    (asserts! (not (is-eq manager tx-sender)) ERR_UNAUTHORIZED)
    
    (map-set cache-managers
      { manager: manager }
      {
        is-authorized: true,
        added-at: stacks-block-height,
        permissions: permissions
      }
    )
    (ok true)
  )
)

(define-public (remove-cache-manager (manager principal))
  (begin
    (asserts! (is-contract-owner tx-sender) ERR_UNAUTHORIZED)
    
    (match (map-get? cache-managers { manager: manager })
      manager-info
      (begin
        (map-set cache-managers
          { manager: manager }
          (merge manager-info { is-authorized: false })
        )
        (ok true)
      )
      ERR_UNAUTHORIZED
    )
  )
)

(define-public (set-chainpulse-contract (contract-principal principal))
  (begin
    (asserts! (is-contract-owner tx-sender) ERR_UNAUTHORIZED)
    (var-set chainpulse-contract (some contract-principal))
    (ok true)
  )
)

(define-public (cleanup-expired-entries (max-cleanup uint))
  (begin
    (asserts! (can-access-cache tx-sender) ERR_UNAUTHORIZED)
    (asserts! (<= max-cleanup u100) ERR_INVALID_SIZE)
    ;; Simplified cleanup - in practice would iterate through entries
    ;; For now, just return success
    (ok u0)
  )
)

;; Read-only functions
(define-read-only (get-cache-entry (cache-key (string-ascii 128)))
  (map-get? cache-entries { cache-key: cache-key })
)

(define-read-only (is-cache-fresh (cache-key (string-ascii 128)))
  (match (map-get? cache-entries { cache-key: cache-key })
    entry-info (not (is-expired (get expires-at entry-info)))
    false
  )
)

(define-read-only (get-cache-stats)
  (let ((total-requests (+ (var-get total-hits) (var-get total-misses))))
    {
      current-size: (var-get current-cache-size),
      max-size: MAX_CACHE_ENTRIES,
      total-hits: (var-get total-hits),
      total-misses: (var-get total-misses),
      total-writes: (var-get total-writes),
      hit-ratio: (if (> total-requests u0)
                   (/ (* (var-get total-hits) u100) total-requests)
                   u0),
      cache-enabled: (var-get cache-enabled),
      utilization: (/ (* (var-get current-cache-size) u100) MAX_CACHE_ENTRIES)
    }
  )
)

(define-read-only (get-daily-stats (date uint))
  (match (map-get? daily-stats { date: date })
    stats-info (some stats-info)
    none
  )
)

(define-read-only (get-manager-info (manager principal))
  (map-get? cache-managers { manager: manager })
)

(define-read-only (get-chainpulse-contract)
  (var-get chainpulse-contract)
)

;; Admin functions
(define-public (enable-cache)
  (begin
    (asserts! (is-contract-owner tx-sender) ERR_UNAUTHORIZED)
    (var-set cache-enabled true)
    (ok true)
  )
)

(define-public (disable-cache)
  (begin
    (asserts! (is-contract-owner tx-sender) ERR_UNAUTHORIZED)
    (var-set cache-enabled false)
    (ok true)
  )
)

(define-public (flush-cache)
  (begin
    (asserts! (is-contract-owner tx-sender) ERR_UNAUTHORIZED)
    ;; Reset cache size - in practice would clear all entries
    (var-set current-cache-size u0)
    (ok true)
  )
)

(define-public (get-cache-health)
  (let ((stats (get-cache-stats)))
    (ok {
      status: (if (var-get cache-enabled) "enabled" "disabled"),
      utilization-percent: (get utilization stats),
      hit-ratio-percent: (get hit-ratio stats),
      total-entries: (get current-size stats),
      health-score: (if (and 
                         (var-get cache-enabled)
                         (< (get utilization stats) u90)
                         (> (get hit-ratio stats) u50))
                     "healthy"
                     "needs-attention")
    })
  )
)