;; AI-Powered Payment Risk Assessment Smart Contract
;; This contract implements a risk assessment system for payments using multiple risk factors

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-INVALID-AMOUNT (err u102))
(define-constant ERR-INVALID-SCORE (err u103))
(define-constant ERR-PAYMENT-BLOCKED (err u104))
(define-constant ERR-INSUFFICIENT-BALANCE (err u105))

;; Risk levels
(define-constant RISK-LOW u1)
(define-constant RISK-MEDIUM u2)
(define-constant RISK-HIGH u3)

;; Data Variables
(define-data-var next-payment-id uint u1)
(define-data-var risk-threshold-low uint u30)
(define-data-var risk-threshold-high uint u70)
(define-data-var ai-oracle-enabled bool true)

;; Data Maps
(define-map user-profiles
  principal
  {
    total-transactions: uint,
    successful-transactions: uint,
    failed-transactions: uint,
    total-volume: uint,
    average-transaction-size: uint,
    last-transaction-time: uint,
    risk-score: uint,
    is-verified: bool,
    reputation-score: uint
  }
)

(define-map payment-requests
  uint
  {
    sender: principal,
    recipient: principal,
    amount: uint,
    risk-score: uint,
    risk-level: uint,
    status: (string-ascii 20),
    timestamp: uint,
    ai-factors: {
      velocity-score: uint,
      pattern-score: uint,
      behavioral-score: uint,
      network-score: uint
    }
  }
)

(define-map risk-factors
  (string-ascii 32)
  {
    weight: uint,
    enabled: bool,
    threshold: uint
  }
)

(define-map user-balances principal uint)

(define-map blacklisted-addresses principal bool)

;; Initialize risk factors
(map-set risk-factors "velocity" { weight: u25, enabled: true, threshold: u5 })
(map-set risk-factors "pattern-anomaly" { weight: u20, enabled: true, threshold: u8 })
(map-set risk-factors "behavioral" { weight: u15, enabled: true, threshold: u6 })
(map-set risk-factors "network-reputation" { weight: u25, enabled: true, threshold: u7 })
(map-set risk-factors "amount-outlier" { weight: u15, enabled: true, threshold: u9 })

;; Private Functions

(define-private (min-uint (a uint) (b uint))
  (if (<= a b) a b)
)

(define-private (max-uint (a uint) (b uint))
  (if (>= a b) a b)
)

(define-private (calculate-velocity-score (user principal) (amount uint))
  (let (
    (profile (default-to 
      { total-transactions: u0, successful-transactions: u0, failed-transactions: u0, 
        total-volume: u0, average-transaction-size: u0, last-transaction-time: u0, 
        risk-score: u0, is-verified: false, reputation-score: u50 }
      (map-get? user-profiles user)))
    (recent-tx-count (get total-transactions profile))
  )
    (if (> recent-tx-count u10)
      (min-uint u100 (* recent-tx-count u8))
      u0
    )
  )
)

(define-private (calculate-pattern-score (user principal) (amount uint))
  (let (
    (profile (default-to 
      { total-transactions: u0, successful-transactions: u0, failed-transactions: u0, 
        total-volume: u0, average-transaction-size: u0, last-transaction-time: u0, 
        risk-score: u0, is-verified: false, reputation-score: u50 }
      (map-get? user-profiles user)))
    (avg-size (get average-transaction-size profile))
    (deviation (if (> avg-size u0)
                 (/ (* (abs-diff amount avg-size) u100) avg-size)
                 u0))
  )
    (if (> deviation u200) u80 (/ deviation u3))
  )
)

(define-private (calculate-behavioral-score (user principal))
  (let (
    (profile (default-to 
      { total-transactions: u0, successful-transactions: u0, failed-transactions: u0, 
        total-volume: u0, average-transaction-size: u0, last-transaction-time: u0, 
        risk-score: u0, is-verified: false, reputation-score: u50 }
      (map-get? user-profiles user)))
    (success-rate (if (> (get total-transactions profile) u0)
                    (/ (* (get successful-transactions profile) u100) 
                       (get total-transactions profile))
                    u100))
  )
    (- u100 success-rate)
  )
)

(define-private (calculate-network-score (user principal))
  (let (
    (profile (default-to 
      { total-transactions: u0, successful-transactions: u0, failed-transactions: u0, 
        total-volume: u0, average-transaction-size: u0, last-transaction-time: u0, 
        risk-score: u0, is-verified: false, reputation-score: u50 }
      (map-get? user-profiles user)))
    (reputation (get reputation-score profile))
    (is-blacklisted (default-to false (map-get? blacklisted-addresses user)))
  )
    (if is-blacklisted
      u100
      (- u100 reputation)
    )
  )
)

(define-private (abs-diff (a uint) (b uint))
  (if (>= a b) (- a b) (- b a))
)

(define-private (calculate-comprehensive-risk-score 
  (velocity uint) (pattern uint) (behavioral uint) (network uint))
  (let (
    (velocity-factor (unwrap-panic (get weight (map-get? risk-factors "velocity"))))
    (pattern-factor (unwrap-panic (get weight (map-get? risk-factors "pattern-anomaly"))))
    (behavioral-factor (unwrap-panic (get weight (map-get? risk-factors "behavioral"))))
    (network-factor (unwrap-panic (get weight (map-get? risk-factors "network-reputation"))))
    (total-weight (+ velocity-factor (+ pattern-factor (+ behavioral-factor network-factor))))
  )
    (/ (+ (* velocity velocity-factor)
          (+ (* pattern pattern-factor)
             (+ (* behavioral behavioral-factor)
                (* network network-factor))))
       total-weight)
  )
)

(define-private (get-risk-level (score uint))
  (if (<= score (var-get risk-threshold-low))
    RISK-LOW
    (if (<= score (var-get risk-threshold-high))
      RISK-MEDIUM
      RISK-HIGH
    )
  )
)

(define-private (update-user-profile-after-payment 
  (user principal) (amount uint) (success bool))
  (let (
    (current-profile (default-to 
      { total-transactions: u0, successful-transactions: u0, failed-transactions: u0, 
        total-volume: u0, average-transaction-size: u0, last-transaction-time: u0, 
        risk-score: u0, is-verified: false, reputation-score: u50 }
      (map-get? user-profiles user)))
    (new-total-tx (+ (get total-transactions current-profile) u1))
    (new-successful (if success 
                      (+ (get successful-transactions current-profile) u1)
                      (get successful-transactions current-profile)))
    (new-failed (if success 
                  (get failed-transactions current-profile)
                  (+ (get failed-transactions current-profile) u1)))
    (new-volume (+ (get total-volume current-profile) amount))
    (new-avg-size (/ new-volume new-total-tx))
  )
    (map-set user-profiles user
      (merge current-profile {
        total-transactions: new-total-tx,
        successful-transactions: new-successful,
        failed-transactions: new-failed,
        total-volume: new-volume,
        average-transaction-size: new-avg-size,
        last-transaction-time: stacks-block-height
      })
    )
  )
)

;; Public Functions

(define-public (deposit (amount uint))
  (let (
    (current-balance (default-to u0 (map-get? user-balances tx-sender)))
  )
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (map-set user-balances tx-sender (+ current-balance amount))
    (ok amount)
  )
)

(define-public (assess-payment-risk (recipient principal) (amount uint))
  (let (
    (payment-id (var-get next-payment-id))
    (velocity-score (calculate-velocity-score tx-sender amount))
    (pattern-score (calculate-pattern-score tx-sender amount))
    (behavioral-score (calculate-behavioral-score tx-sender))
    (network-score (calculate-network-score tx-sender))
    (comprehensive-score (calculate-comprehensive-risk-score 
                          velocity-score pattern-score behavioral-score network-score))
    (risk-level (get-risk-level comprehensive-score))
  )
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    
    ;; Store payment request
    (map-set payment-requests payment-id {
      sender: tx-sender,
      recipient: recipient,
      amount: amount,
      risk-score: comprehensive-score,
      risk-level: risk-level,
      status: "assessed",
      timestamp: stacks-block-height,
      ai-factors: {
        velocity-score: velocity-score,
        pattern-score: pattern-score,
        behavioral-score: behavioral-score,
        network-score: network-score
      }
    })
    
    (var-set next-payment-id (+ payment-id u1))
    
    (ok {
      payment-id: payment-id,
      risk-score: comprehensive-score,
      risk-level: risk-level,
      factors: {
        velocity: velocity-score,
        pattern: pattern-score,
        behavioral: behavioral-score,
        network: network-score
      }
    })
  )
)

(define-public (execute-payment (payment-id uint))
  (let (
    (payment-data (unwrap! (map-get? payment-requests payment-id) ERR-NOT-FOUND))
    (sender (get sender payment-data))
    (recipient (get recipient payment-data))
    (amount (get amount payment-data))
    (risk-level (get risk-level payment-data))
    (sender-balance (default-to u0 (map-get? user-balances sender)))
    (recipient-balance (default-to u0 (map-get? user-balances recipient)))
  )
    (asserts! (is-eq tx-sender sender) ERR-OWNER-ONLY)
    (asserts! (>= sender-balance amount) ERR-INSUFFICIENT-BALANCE)
    (asserts! (not (is-eq risk-level RISK-HIGH)) ERR-PAYMENT-BLOCKED)
    
    ;; Execute payment
    (map-set user-balances sender (- sender-balance amount))
    (map-set user-balances recipient (+ recipient-balance amount))
    
    ;; Update payment status
    (map-set payment-requests payment-id
      (merge payment-data { status: "completed" }))
    
    ;; Update user profiles
    (update-user-profile-after-payment sender amount true)
    (update-user-profile-after-payment recipient amount true)
    
    (ok { payment-id: payment-id, amount: amount, status: "completed" })
  )
)

(define-public (update-risk-factor 
  (factor-name (string-ascii 32)) (weight uint) (enabled bool) (threshold uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (asserts! (<= weight u100) ERR-INVALID-SCORE)
    (map-set risk-factors factor-name 
      { weight: weight, enabled: enabled, threshold: threshold })
    (ok true)
  )
)

(define-public (set-risk-thresholds (low uint) (high uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (asserts! (< low high) ERR-INVALID-SCORE)
    (asserts! (<= high u100) ERR-INVALID-SCORE)
    (var-set risk-threshold-low low)
    (var-set risk-threshold-high high)
    (ok true)
  )
)

(define-public (add-to-blacklist (user principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (map-set blacklisted-addresses user true)
    (ok true)
  )
)

(define-public (remove-from-blacklist (user principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (map-delete blacklisted-addresses user)
    (ok true)
  )
)

(define-public (verify-user (user principal))
  (let (
    (current-profile (default-to 
      { total-transactions: u0, successful-transactions: u0, failed-transactions: u0, 
        total-volume: u0, average-transaction-size: u0, last-transaction-time: u0, 
        risk-score: u0, is-verified: false, reputation-score: u50 }
      (map-get? user-profiles user)))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (map-set user-profiles user 
      (merge current-profile { is-verified: true, reputation-score: u80 }))
    (ok true)
  )
)

;; Read-only Functions

(define-read-only (get-user-profile (user principal))
  (map-get? user-profiles user)
)

(define-read-only (get-user-balance (user principal))
  (default-to u0 (map-get? user-balances user))
)

(define-read-only (get-payment-details (payment-id uint))
  (map-get? payment-requests payment-id)
)

(define-read-only (get-risk-factor (factor-name (string-ascii 32)))
  (map-get? risk-factors factor-name)
)

(define-read-only (get-risk-thresholds)
  { low: (var-get risk-threshold-low), high: (var-get risk-threshold-high) }
)

(define-read-only (is-blacklisted (user principal))
  (default-to false (map-get? blacklisted-addresses user))
)

(define-read-only (get-ai-assessment (user principal) (amount uint))
  (let (
    (velocity-score (calculate-velocity-score user amount))
    (pattern-score (calculate-pattern-score user amount))
    (behavioral-score (calculate-behavioral-score user))
    (network-score (calculate-network-score user))
    (comprehensive-score (calculate-comprehensive-risk-score 
                          velocity-score pattern-score behavioral-score network-score))
  )
    {
      overall-risk-score: comprehensive-score,
      risk-level: (get-risk-level comprehensive-score),
      breakdown: {
        velocity: velocity-score,
        pattern: pattern-score,
        behavioral: behavioral-score,
        network: network-score
      }
    }
  )
)