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