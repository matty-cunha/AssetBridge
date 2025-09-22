
;; title: AssetBridge
;; version: 1.0.0
;; summary: Cross-chain AMM liquidity pool for Bitcoin asset tokenization on Stacks
;; description: A decentralized exchange protocol enabling seamless trading of Bitcoin-backed assets
;;              with automated market making capabilities and cross-chain bridge functionality

;; traits
(define-trait sip-010-trait
  (
    (transfer (uint principal principal (optional (buff 34))) (response bool uint))
    (get-name () (response (string-ascii 32) uint))
    (get-symbol () (response (string-ascii 32) uint))
    (get-decimals () (response uint uint))
    (get-balance (principal) (response uint uint))
    (get-total-supply () (response uint uint))
    (get-token-uri () (response (optional (string-utf8 256)) uint))
  )
)

;; token definitions
(define-fungible-token asb-token)

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INSUFFICIENT_BALANCE (err u101))
(define-constant ERR_INVALID_AMOUNT (err u102))
(define-constant ERR_POOL_NOT_FOUND (err u103))
(define-constant ERR_SLIPPAGE_TOO_HIGH (err u104))
(define-constant ERR_INSUFFICIENT_LIQUIDITY (err u105))
(define-constant ERR_INVALID_TOKEN (err u106))
(define-constant ERR_POOL_ALREADY_EXISTS (err u107))
(define-constant ERR_MIN_LIQUIDITY_NOT_MET (err u108))

(define-constant FEE_BASIS_POINTS u30) ;; 0.3% fee
(define-constant MIN_LIQUIDITY u1000)
(define-constant SCALING_FACTOR u1000000) ;; For precision in calculations

;; data vars
(define-data-var total-pools uint u0)
(define-data-var protocol-fee-rate uint u5) ;; 0.05% protocol fee
(define-data-var paused bool false)

;; data maps
(define-map pools
  { token-a: principal, token-b: principal }
  {
    reserve-a: uint,
    reserve-b: uint,
    total-supply: uint,
    last-price-a: uint,
    last-price-b: uint,
    fee-rate: uint
  }
)

(define-map user-liquidity
  { user: principal, token-a: principal, token-b: principal }
  { liquidity: uint }
)

(define-map authorized-tokens principal bool)

(define-map bridge-deposits
  { tx-id: (buff 32), user: principal }
  {
    token: principal,
    amount: uint,
    target-chain: (string-ascii 20),
    processed: bool
  }
)

(define-map bridge-withdrawals
  { withdrawal-id: uint }
  {
    user: principal,
    token: principal,
    amount: uint,
    source-chain: (string-ascii 20),
    completed: bool
  }
)

(define-data-var next-withdrawal-id uint u0)

;; public functions

;; Initialize a new liquidity pool
(define-public (create-pool (token-a <sip-010-trait>) (token-b <sip-010-trait>)
                           (amount-a uint) (amount-b uint))
  (let (
    (token-a-principal (contract-of token-a))
    (token-b-principal (contract-of token-b))
    (pool-key { token-a: token-a-principal, token-b: token-b-principal })
  )
    (asserts! (not (var-get paused)) ERR_UNAUTHORIZED)
    (asserts! (> amount-a u0) ERR_INVALID_AMOUNT)
    (asserts! (> amount-b u0) ERR_INVALID_AMOUNT)
    (asserts! (is-none (map-get? pools pool-key)) ERR_POOL_ALREADY_EXISTS)
    (asserts! (default-to false (map-get? authorized-tokens token-a-principal)) ERR_INVALID_TOKEN)
    (asserts! (default-to false (map-get? authorized-tokens token-b-principal)) ERR_INVALID_TOKEN)

    ;; Transfer tokens from user
    (try! (contract-call? token-a transfer amount-a tx-sender (as-contract tx-sender) none))
    (try! (contract-call? token-b transfer amount-b tx-sender (as-contract tx-sender) none))

    ;; Calculate initial liquidity (geometric mean approximation)
    (let ((initial-liquidity (+ amount-a amount-b)))
      (asserts! (>= initial-liquidity MIN_LIQUIDITY) ERR_MIN_LIQUIDITY_NOT_MET)

      ;; Create pool
      (map-set pools pool-key {
        reserve-a: amount-a,
        reserve-b: amount-b,
        total-supply: initial-liquidity,
        last-price-a: (/ (* amount-b SCALING_FACTOR) amount-a),
        last-price-b: (/ (* amount-a SCALING_FACTOR) amount-b),
        fee-rate: FEE_BASIS_POINTS
      })

      ;; Record user liquidity
      (map-set user-liquidity
        { user: tx-sender, token-a: token-a-principal, token-b: token-b-principal }
        { liquidity: initial-liquidity }
      )

      ;; Increment pool count
      (var-set total-pools (+ (var-get total-pools) u1))

      (ok initial-liquidity)
    )
  )
)

;; Add liquidity to existing pool
(define-public (add-liquidity (token-a <sip-010-trait>) (token-b <sip-010-trait>)
                             (amount-a uint) (amount-b uint) (min-liquidity uint))
  (let (
    (token-a-principal (contract-of token-a))
    (token-b-principal (contract-of token-b))
    (pool-key { token-a: token-a-principal, token-b: token-b-principal })
    (pool-data (unwrap! (map-get? pools pool-key) ERR_POOL_NOT_FOUND))
  )
    (asserts! (not (var-get paused)) ERR_UNAUTHORIZED)
    (asserts! (> amount-a u0) ERR_INVALID_AMOUNT)
    (asserts! (> amount-b u0) ERR_INVALID_AMOUNT)

    (let (
      (reserve-a (get reserve-a pool-data))
      (reserve-b (get reserve-b pool-data))
      (total-supply (get total-supply pool-data))
      (liquidity-a (/ (* amount-a total-supply) reserve-a))
      (liquidity-b (/ (* amount-b total-supply) reserve-b))
      (liquidity (if (<= liquidity-a liquidity-b) liquidity-a liquidity-b))
    )
      (asserts! (>= liquidity min-liquidity) ERR_SLIPPAGE_TOO_HIGH)

      ;; Transfer tokens
      (try! (contract-call? token-a transfer amount-a tx-sender (as-contract tx-sender) none))
      (try! (contract-call? token-b transfer amount-b tx-sender (as-contract tx-sender) none))

      ;; Update pool reserves
      (map-set pools pool-key (merge pool-data {
        reserve-a: (+ reserve-a amount-a),
        reserve-b: (+ reserve-b amount-b),
        total-supply: (+ total-supply liquidity)
      }))

      ;; Update user liquidity
      (let ((current-liquidity (default-to { liquidity: u0 }
              (map-get? user-liquidity { user: tx-sender, token-a: token-a-principal, token-b: token-b-principal }))))
        (map-set user-liquidity
          { user: tx-sender, token-a: token-a-principal, token-b: token-b-principal }
          { liquidity: (+ (get liquidity current-liquidity) liquidity) }
        )
      )

      (ok liquidity)
    )
  )
)

;; Swap tokens in the AMM
(define-public (swap (token-in <sip-010-trait>) (token-out <sip-010-trait>)
                    (amount-in uint) (min-amount-out uint))
  (let (
    (token-in-principal (contract-of token-in))
    (token-out-principal (contract-of token-out))
    (pool-key { token-a: token-in-principal, token-b: token-out-principal })
    (pool-data (unwrap! (map-get? pools pool-key) ERR_POOL_NOT_FOUND))
  )
    (asserts! (not (var-get paused)) ERR_UNAUTHORIZED)
    (asserts! (> amount-in u0) ERR_INVALID_AMOUNT)

    (let (
      (reserve-in (get reserve-a pool-data))
      (reserve-out (get reserve-b pool-data))
      (fee-rate (get fee-rate pool-data))
      (amount-in-with-fee (- amount-in (/ (* amount-in fee-rate) u10000)))
      (amount-out (/ (* amount-in-with-fee reserve-out) (+ reserve-in amount-in-with-fee)))
    )
      (asserts! (>= amount-out min-amount-out) ERR_SLIPPAGE_TOO_HIGH)
      (asserts! (< amount-out reserve-out) ERR_INSUFFICIENT_LIQUIDITY)

      ;; Transfer tokens
      (try! (contract-call? token-in transfer amount-in tx-sender (as-contract tx-sender) none))
      (try! (as-contract (contract-call? token-out transfer amount-out tx-sender tx-sender none)))

      ;; Update reserves
      (map-set pools pool-key (merge pool-data {
        reserve-a: (+ reserve-in amount-in),
        reserve-b: (- reserve-out amount-out),
        last-price-a: (/ (* reserve-out SCALING_FACTOR) reserve-in),
        last-price-b: (/ (* reserve-in SCALING_FACTOR) reserve-out)
      }))

      (ok amount-out)
    )
  )
)

;; Remove liquidity from pool
(define-public (remove-liquidity (token-a <sip-010-trait>) (token-b <sip-010-trait>)
                                (liquidity uint) (min-amount-a uint) (min-amount-b uint))
  (let (
    (token-a-principal (contract-of token-a))
    (token-b-principal (contract-of token-b))
    (pool-key { token-a: token-a-principal, token-b: token-b-principal })
    (pool-data (unwrap! (map-get? pools pool-key) ERR_POOL_NOT_FOUND))
    (user-liq-data (unwrap! (map-get? user-liquidity
                              { user: tx-sender, token-a: token-a-principal, token-b: token-b-principal })
                            ERR_INSUFFICIENT_BALANCE))
  )
    (asserts! (>= (get liquidity user-liq-data) liquidity) ERR_INSUFFICIENT_BALANCE)

    (let (
      (total-supply (get total-supply pool-data))
      (reserve-a (get reserve-a pool-data))
      (reserve-b (get reserve-b pool-data))
      (amount-a (/ (* liquidity reserve-a) total-supply))
      (amount-b (/ (* liquidity reserve-b) total-supply))
    )
      (asserts! (>= amount-a min-amount-a) ERR_SLIPPAGE_TOO_HIGH)
      (asserts! (>= amount-b min-amount-b) ERR_SLIPPAGE_TOO_HIGH)

      ;; Transfer tokens back to user
      (try! (as-contract (contract-call? token-a transfer amount-a tx-sender tx-sender none)))
      (try! (as-contract (contract-call? token-b transfer amount-b tx-sender tx-sender none)))

      ;; Update pool
      (map-set pools pool-key (merge pool-data {
        reserve-a: (- reserve-a amount-a),
        reserve-b: (- reserve-b amount-b),
        total-supply: (- total-supply liquidity)
      }))

      ;; Update user liquidity
      (map-set user-liquidity
        { user: tx-sender, token-a: token-a-principal, token-b: token-b-principal }
        { liquidity: (- (get liquidity user-liq-data) liquidity) }
      )

      (ok { amount-a: amount-a, amount-b: amount-b })
    )
  )
)

;; Bridge deposit function
(define-public (bridge-deposit (token <sip-010-trait>) (amount uint)
                              (target-chain (string-ascii 20)) (tx-id (buff 32)))
  (let ((token-principal (contract-of token)))
    (asserts! (not (var-get paused)) ERR_UNAUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (default-to false (map-get? authorized-tokens token-principal)) ERR_INVALID_TOKEN)

    ;; Transfer tokens to contract
    (try! (contract-call? token transfer amount tx-sender (as-contract tx-sender) none))

    ;; Record deposit
    (map-set bridge-deposits
      { tx-id: tx-id, user: tx-sender }
      {
        token: token-principal,
        amount: amount,
        target-chain: target-chain,
        processed: false
      }
    )

    (ok true)
  )
)

;; Admin functions
(define-public (authorize-token (token principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (map-set authorized-tokens token true)
    (ok true)
  )
)

(define-public (set-protocol-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (<= new-fee u100) ERR_INVALID_AMOUNT) ;; Max 1%
    (var-set protocol-fee-rate new-fee)
    (ok true)
  )
)

(define-public (toggle-pause)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set paused (not (var-get paused)))
    (ok (var-get paused))
  )
)

;; read only functions

(define-read-only (get-pool (token-a principal) (token-b principal))
  (map-get? pools { token-a: token-a, token-b: token-b })
)

(define-read-only (get-user-liquidity (user principal) (token-a principal) (token-b principal))
  (map-get? user-liquidity { user: user, token-a: token-a, token-b: token-b })
)

(define-read-only (get-swap-quote (token-a principal) (token-b principal) (amount-in uint))
  (match (map-get? pools { token-a: token-a, token-b: token-b })
    pool-data
    (let (
      (reserve-a (get reserve-a pool-data))
      (reserve-b (get reserve-b pool-data))
      (fee-rate (get fee-rate pool-data))
      (amount-in-with-fee (- amount-in (/ (* amount-in fee-rate) u10000)))
      (amount-out (/ (* amount-in-with-fee reserve-b) (+ reserve-a amount-in-with-fee)))
    )
      (ok amount-out)
    )
    ERR_POOL_NOT_FOUND
  )
)

(define-read-only (is-token-authorized (token principal))
  (default-to false (map-get? authorized-tokens token))
)

(define-read-only (get-total-pools)
  (var-get total-pools)
)

(define-read-only (is-paused)
  (var-get paused)
)

(define-read-only (get-protocol-fee-rate)
  (var-get protocol-fee-rate)
)

;; private functions

;; Initialize contract with ASB token authorization
(map-set authorized-tokens (as-contract tx-sender) true)
