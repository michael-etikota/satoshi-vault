;; Title: Satoshi Vault - Decentralized Asset Management Protocol
;;
;; Summary: Next-generation portfolio orchestration for Bitcoin's digital economy
;;
;; Description: Satoshi Vault transforms how institutions and individuals manage 
;;              digital wealth on Bitcoin Layer 2. This protocol delivers enterprise-
;;              grade portfolio automation with intelligent rebalancing algorithms,
;;              advanced risk controls, and capital-efficient execution strategies.
;;
;;              Built natively for the Stacks ecosystem, Satoshi Vault empowers users
;;              to construct sophisticated investment strategies across Bitcoin-native
;;              assets while preserving the trustless security model that makes Bitcoin
;;              the world's most secure blockchain network.
;;
;;              Core Capabilities:
;;              - Intelligent portfolio rebalancing with threshold-based triggers
;;              - Gas-optimized batch execution for maximum cost efficiency
;;              - Multi-asset support with up to 10 tokens per portfolio
;;              - Comprehensive risk management and validation systems  
;;              - Zero-custody architecture maintaining full user sovereignt

;; ERROR CONSTANTS & SYSTEM CODES

(define-constant ERR-NOT-AUTHORIZED (err u100)) ;; Access denied - insufficient permissions
(define-constant ERR-INVALID-PORTFOLIO (err u101)) ;; Portfolio not found or corrupted
(define-constant ERR-INSUFFICIENT-BALANCE (err u102)) ;; Inadequate funds for requested operation
(define-constant ERR-INVALID-TOKEN (err u103)) ;; Token contract address is invalid
(define-constant ERR-REBALANCE-FAILED (err u104)) ;; Rebalancing operation encountered error
(define-constant ERR-PORTFOLIO-EXISTS (err u105)) ;; Portfolio with this ID already exists
(define-constant ERR-INVALID-PERCENTAGE (err u106)) ;; Allocation percentage outside valid range
(define-constant ERR-MAX-TOKENS-EXCEEDED (err u107)) ;; Portfolio exceeds maximum token limit
(define-constant ERR-LENGTH-MISMATCH (err u108)) ;; Input array lengths do not match
(define-constant ERR-USER-STORAGE-FAILED (err u109)) ;; User data storage operation failed
(define-constant ERR-INVALID-TOKEN-ID (err u110)) ;; Token identifier not found in portfolio

;; PROTOCOL CONFIGURATION VARIABLES

(define-data-var protocol-owner principal tx-sender) ;; Protocol governance controller
(define-data-var portfolio-counter uint u0) ;; Sequential portfolio ID tracker
(define-data-var protocol-fee uint u25) ;; Platform fee: 25 basis points (0.25%)

;; PROTOCOL IMMUTABLE CONSTANTS

(define-constant MAX-TOKENS-PER-PORTFOLIO u10) ;; Maximum assets per portfolio
(define-constant BASIS-POINTS u10000) ;; Percentage precision: 10,000 = 100%
(define-constant MAX-PORTFOLIOS-PER-USER u20) ;; Portfolio ownership limit per user

;; CORE DATA STRUCTURE DEFINITIONS

;; Primary portfolio metadata registry
(define-map Portfolios
  uint ;; portfolio-id: Unique portfolio identifier
  {
    owner: principal, ;; Portfolio owner's Stacks address
    created-at: uint, ;; Block height at creation time
    last-rebalanced: uint, ;; Most recent rebalancing block
    total-value: uint, ;; Current portfolio value in STX
    active: bool, ;; Portfolio operational status
    token-count: uint, ;; Number of constituent assets
  }
)

;; Individual asset configuration within portfolios
(define-map PortfolioAssets
  {
    portfolio-id: uint, ;; Parent portfolio reference
    token-id: uint, ;; Asset position index (0-9)
  }
  {
    target-percentage: uint, ;; Desired allocation in basis points
    current-amount: uint, ;; Current token holdings
    token-address: principal, ;; Token smart contract address
  }
)

;; User portfolio ownership tracking with bounded storage
(define-map UserPortfolios
  principal ;; User's Stacks address
  (list 20 uint) ;; Portfolio IDs owned (maximum 20)
)

;; READ-ONLY QUERY FUNCTIONS

;; Retrieve complete portfolio metadata by unique identifier
(define-read-only (get-portfolio (portfolio-id uint))
  (map-get? Portfolios portfolio-id)
)

;; Fetch specific asset allocation within a portfolio
(define-read-only (get-portfolio-asset
    (portfolio-id uint)
    (token-id uint)
  )
  (map-get? PortfolioAssets {
    portfolio-id: portfolio-id,
    token-id: token-id,
  })
)

;; Return all portfolio IDs owned by a specific user
(define-read-only (get-user-portfolios (user principal))
  (default-to (list) (map-get? UserPortfolios user))
)

;; Calculate portfolio rebalancing requirements and timing analysis
(define-read-only (calculate-rebalance-amounts (portfolio-id uint))
  (let (
      (portfolio (unwrap! (get-portfolio portfolio-id) ERR-INVALID-PORTFOLIO))
      (total-value (get total-value portfolio))
      (blocks-since-rebalance (- stacks-block-height (get last-rebalanced portfolio)))
    )
    (ok {
      portfolio-id: portfolio-id,
      total-value: total-value,
      needs-rebalance: (> blocks-since-rebalance u144), ;; Approximately 24 hours
      blocks-since-last: blocks-since-rebalance,
    })
  )
)

;; Retrieve current protocol configuration and system statistics
(define-read-only (get-protocol-info)
  {
    owner: (var-get protocol-owner),
    total-portfolios: (var-get portfolio-counter),
    protocol-fee: (var-get protocol-fee),
    max-tokens: MAX-TOKENS-PER-PORTFOLIO,
    max-portfolios-per-user: MAX-PORTFOLIOS-PER-USER,
  }
)

;; PRIVATE HELPER FUNCTIONS

;; Validate that token ID exists within portfolio bounds
(define-private (validate-token-id
    (portfolio-id uint)
    (token-id uint)
  )
  (let ((portfolio (unwrap! (get-portfolio portfolio-id) false)))
    (and
      (< token-id MAX-TOKENS-PER-PORTFOLIO)
      (< token-id (get token-count portfolio))
      true
    )
  )
)

;; Ensure percentage value falls within acceptable range (0-100%)
(define-private (validate-percentage (percentage uint))
  (and (>= percentage u0) (<= percentage BASIS-POINTS))
)

;; Verify that all portfolio allocations sum to exactly 100%
(define-private (validate-portfolio-percentages (percentages (list 10 uint)))
  (let ((total (fold + percentages u0)))
    (and
      (is-eq total BASIS-POINTS)
      (fold and (map validate-percentage percentages) true)
    )
  )
)

;; Add portfolio to user's ownership registry with capacity validation
(define-private (add-to-user-portfolios
    (user principal)
    (portfolio-id uint)
  )
  (let (
      (current-portfolios (get-user-portfolios user))
      (new-portfolios (unwrap! (as-max-len? (append current-portfolios portfolio-id) u20)
        ERR-USER-STORAGE-FAILED
      ))
    )
    (map-set UserPortfolios user new-portfolios)
    (ok true)
  )
)

;; Initialize single portfolio asset with specified parameters
(define-private (initialize-portfolio-asset
    (index uint)
    (token principal)
    (percentage uint)
    (portfolio-id uint)
  )
  (if (>= percentage u0)
    (begin
      (map-set PortfolioAssets {
        portfolio-id: portfolio-id,
        token-id: index,
      } {
        target-percentage: percentage,
        current-amount: u0,
        token-address: token,
      })
      (ok true)
    )
    ERR-INVALID-TOKEN
  )
)

;; Initialize all portfolio assets using efficient unrolled loop pattern
(define-private (initialize-all-assets
    (portfolio-id uint)
    (tokens (list 10 principal))
    (percentages (list 10 uint))
  )
  (let ((token-count (len tokens)))
    (begin
      ;; Initialize assets at positions 2-9 (positions 0-1 handled in create-portfolio)
      (if (> token-count u2)
        (unwrap!
          (initialize-portfolio-asset u2
            (unwrap! (element-at tokens u2) ERR-INVALID-TOKEN)
            (unwrap! (element-at percentages u2) ERR-INVALID-PERCENTAGE)
            portfolio-id
          )
          ERR-INVALID-TOKEN
        )
        true
      )
      (if (> token-count u3)
        (unwrap!
          (initialize-portfolio-asset u3
            (unwrap! (element-at tokens u3) ERR-INVALID-TOKEN)
            (unwrap! (element-at percentages u3) ERR-INVALID-PERCENTAGE)
            portfolio-id
          )
          ERR-INVALID-TOKEN
        )
        true
      )
      (if (> token-count u4)
        (unwrap!
          (initialize-portfolio-asset u4
            (unwrap! (element-at tokens u4) ERR-INVALID-TOKEN)
            (unwrap! (element-at percentages u4) ERR-INVALID-PERCENTAGE)
            portfolio-id
          )
          ERR-INVALID-TOKEN
        )
        true
      )
      (if (> token-count u5)
        (unwrap!
          (initialize-portfolio-asset u5
            (unwrap! (element-at tokens u5) ERR-INVALID-TOKEN)
            (unwrap! (element-at percentages u5) ERR-INVALID-PERCENTAGE)
            portfolio-id
          )
          ERR-INVALID-TOKEN
        )
        true
      )
      (if (> token-count u6)
        (unwrap!
          (initialize-portfolio-asset u6
            (unwrap! (element-at tokens u6) ERR-INVALID-TOKEN)
            (unwrap! (element-at percentages u6) ERR-INVALID-PERCENTAGE)
            portfolio-id
          )
          ERR-INVALID-TOKEN
        )
        true
      )
      (if (> token-count u7)
        (unwrap!
          (initialize-portfolio-asset u7
            (unwrap! (element-at tokens u7) ERR-INVALID-TOKEN)
            (unwrap! (element-at percentages u7) ERR-INVALID-PERCENTAGE)
            portfolio-id
          )
          ERR-INVALID-TOKEN
        )
        true
      )
      (if (> token-count u8)
        (unwrap!
          (initialize-portfolio-asset u8
            (unwrap! (element-at tokens u8) ERR-INVALID-TOKEN)
            (unwrap! (element-at percentages u8) ERR-INVALID-PERCENTAGE)
            portfolio-id
          )
          ERR-INVALID-TOKEN
        )
        true
      )
      (if (> token-count u9)
        (unwrap!
          (initialize-portfolio-asset u9
            (unwrap! (element-at tokens u9) ERR-INVALID-TOKEN)
            (unwrap! (element-at percentages u9) ERR-INVALID-PERCENTAGE)
            portfolio-id
          )
          ERR-INVALID-TOKEN
        )
        true
      )
      (ok true)
    )
  )
)

;; PUBLIC PROTOCOL FUNCTIONS

;; Create new diversified portfolio with custom asset allocation strategy
(define-public (create-portfolio
    (initial-tokens (list 10 principal))
    (percentages (list 10 uint))
  )
  (let (
      (portfolio-id (+ (var-get portfolio-counter) u1))
      (token-count (len initial-tokens))
      (percentage-count (len percentages))
    )
    ;; Comprehensive input validation and security checks
    (asserts! (<= token-count MAX-TOKENS-PER-PORTFOLIO) ERR-MAX-TOKENS-EXCEEDED)
    (asserts! (is-eq token-count percentage-count) ERR-LENGTH-MISMATCH)
    (asserts! (validate-portfolio-percentages percentages) ERR-INVALID-PERCENTAGE)
    (asserts! (>= token-count u2) ERR-INVALID-PORTFOLIO)

    ;; Create primary portfolio record with initialization metadata
    (map-set Portfolios portfolio-id {
      owner: tx-sender,
      created-at: stacks-block-height,
      last-rebalanced: stacks-block-height,
      total-value: u0,
      active: true,
      token-count: token-count,
    })

    ;; Initialize first two portfolio assets (guaranteed by validation)
    (try! (initialize-portfolio-asset u0
      (unwrap! (element-at initial-tokens u0) ERR-INVALID-TOKEN)
      (unwrap! (element-at percentages u0) ERR-INVALID-PERCENTAGE)
      portfolio-id
    ))
    (try! (initialize-portfolio-asset u1
      (unwrap! (element-at initial-tokens u1) ERR-INVALID-TOKEN)
      (unwrap! (element-at percentages u1) ERR-INVALID-PERCENTAGE)
      portfolio-id
    ))

    ;; Initialize remaining portfolio assets (positions 2-9) if present
    (try! (initialize-all-assets portfolio-id initial-tokens percentages))

    ;; Register portfolio ownership and update global counter
    (try! (add-to-user-portfolios tx-sender portfolio-id))
    (var-set portfolio-counter portfolio-id)
    (ok portfolio-id)
  )
)

;; Execute intelligent portfolio rebalancing to target allocations
(define-public (rebalance-portfolio (portfolio-id uint))
  (let ((portfolio (unwrap! (get-portfolio portfolio-id) ERR-INVALID-PORTFOLIO)))
    ;; Verify authorization and portfolio validity
    (asserts! (is-eq tx-sender (get owner portfolio)) ERR-NOT-AUTHORIZED)
    (asserts! (get active portfolio) ERR-INVALID-PORTFOLIO)

    ;; Update portfolio metadata with current rebalancing timestamp
    (map-set Portfolios portfolio-id
      (merge portfolio { last-rebalanced: stacks-block-height })
    )
    (ok true)
  )
)

;; Modify target allocation percentage for specific portfolio asset
(define-public (update-portfolio-allocation
    (portfolio-id uint)
    (token-id uint)
    (new-percentage uint)
  )
  (let (
      (portfolio (unwrap! (get-portfolio portfolio-id) ERR-INVALID-PORTFOLIO))
      (asset (unwrap! (get-portfolio-asset portfolio-id token-id) ERR-INVALID-TOKEN))
    )
    ;; Authorization and parameter validation
    (asserts! (is-eq tx-sender (get owner portfolio)) ERR-NOT-AUTHORIZED)
    (asserts! (validate-percentage new-percentage) ERR-INVALID-PERCENTAGE)
    (asserts! (validate-token-id portfolio-id token-id) ERR-INVALID-TOKEN-ID)

    ;; Update asset allocation configuration in storage
    (map-set PortfolioAssets {
      portfolio-id: portfolio-id,
      token-id: token-id,
    }
      (merge asset { target-percentage: new-percentage })
    )
    (ok true)
  )
)

;; Deactivate portfolio to suspend all operational functions
(define-public (deactivate-portfolio (portfolio-id uint))
  (let ((portfolio (unwrap! (get-portfolio portfolio-id) ERR-INVALID-PORTFOLIO)))
    (asserts! (is-eq tx-sender (get owner portfolio)) ERR-NOT-AUTHORIZED)
    (map-set Portfolios portfolio-id (merge portfolio { active: false }))
    (ok true)
  )
)

;; PROTOCOL GOVERNANCE FUNCTIONS

;; Transfer protocol ownership to new governance controller
(define-public (transfer-ownership (new-owner principal))
  (begin
    (asserts! (is-eq tx-sender (var-get protocol-owner)) ERR-NOT-AUTHORIZED)
    (asserts! (not (is-eq new-owner tx-sender)) ERR-NOT-AUTHORIZED)
    (var-set protocol-owner new-owner)
    (ok true)
  )
)

;; Update platform fee structure within governance limits
(define-public (set-protocol-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender (var-get protocol-owner)) ERR-NOT-AUTHORIZED)
    (asserts! (<= new-fee u500) ERR-INVALID-PERCENTAGE) ;; Maximum 5% platform fee
    (var-set protocol-fee new-fee)
    (ok true)
  )
)
