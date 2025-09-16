;; STX Yield Farming Protocol
;; Enables users to stake STX tokens and earn rewards

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_INSUFFICIENT_BALANCE (err u201))
(define-constant ERR_POOL_NOT_FOUND (err u202))
(define-constant ERR_INVALID_AMOUNT (err u203))
(define-constant ERR_NO_REWARDS (err u204))
(define-constant ERR_POOL_INACTIVE (err u205))
(define-constant ERR_INVALID_INPUT (err u206))

;; Pool configuration
(define-map farming-pools uint {
    name: (string-ascii 50),
    reward-rate: uint,
    total-staked: uint,
    active: bool,
    start-block: uint,
    end-block: uint
})

;; User stakes
(define-map user-stakes { user: principal, pool-id: uint } {
    amount: uint,
    reward-debt: uint,
    last-claim-block: uint
})

;; Pool rewards tracking
(define-map pool-rewards uint {
    accumulated-per-token: uint,
    last-reward-block: uint,
    total-rewards-distributed: uint
})

(define-data-var next-pool-id uint u1)
(define-data-var total-reward-tokens uint u0)

;; Create a new farming pool
(define-public (create-pool (name (string-ascii 50)) (reward-rate uint) (duration uint))
    (let ((pool-id (var-get next-pool-id))
          (start-block stacks-block-height)
          (end-block (+ stacks-block-height duration)))
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (> reward-rate u0) ERR_INVALID_AMOUNT)
        (asserts! (> duration u0) ERR_INVALID_AMOUNT)
        (asserts! (<= duration u525600) ERR_INVALID_AMOUNT) ;; Max ~1 year in blocks
        ;; Validate name is not empty
        (asserts! (> (len name) u0) ERR_INVALID_INPUT)
        
        (map-set farming-pools pool-id {
            name: name,
            reward-rate: reward-rate,
            total-staked: u0,
            active: true,
            start-block: start-block,
            end-block: end-block
        })
        
        (map-set pool-rewards pool-id {
            accumulated-per-token: u0,
            last-reward-block: start-block,
            total-rewards-distributed: u0
        })
        
        (var-set next-pool-id (+ pool-id u1))
        (ok pool-id)
    )
)

;; Stake STX tokens in a pool
(define-public (stake (pool-id uint) (amount uint))
    (let ((user tx-sender)
          (pool-data (unwrap! (map-get? farming-pools pool-id) ERR_POOL_NOT_FOUND))
          (current-stake (default-to { amount: u0, reward-debt: u0, last-claim-block: stacks-block-height } 
                                    (map-get? user-stakes { user: user, pool-id: pool-id }))))
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (get active pool-data) ERR_POOL_INACTIVE)
        (asserts! (<= stacks-block-height (get end-block pool-data)) ERR_POOL_INACTIVE)
        
        ;; Update pool rewards before staking
        (try! (update-pool-rewards pool-id))
        
        ;; Transfer STX to contract
        (try! (stx-transfer? amount user (as-contract tx-sender)))
        
        ;; Update user stake
        (let ((new-amount (+ (get amount current-stake) amount))
              (pool-rewards-data (unwrap-panic (map-get? pool-rewards pool-id))))
            (map-set user-stakes { user: user, pool-id: pool-id } {
                amount: new-amount,
                reward-debt: (/ (* new-amount (get accumulated-per-token pool-rewards-data)) u1000000),
                last-claim-block: stacks-block-height
            })
            
            ;; Update pool total
            (map-set farming-pools pool-id 
                (merge pool-data { total-staked: (+ (get total-staked pool-data) amount) }))
            
            (ok amount)
        )
    )
)

;; Unstake STX tokens from a pool
(define-public (unstake (pool-id uint) (amount uint))
    (let ((user tx-sender))
        ;; Input validation
        (asserts! (> pool-id u0) ERR_INVALID_INPUT)
        (asserts! (< pool-id (var-get next-pool-id)) ERR_POOL_NOT_FOUND)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        
        (let ((pool-data (unwrap! (map-get? farming-pools pool-id) ERR_POOL_NOT_FOUND))
              (user-stake (unwrap! (map-get? user-stakes { user: user, pool-id: pool-id }) ERR_INSUFFICIENT_BALANCE)))
            (asserts! (>= (get amount user-stake) amount) ERR_INSUFFICIENT_BALANCE)
            
            ;; Update pool rewards before unstaking
            (try! (update-pool-rewards pool-id))
            
            ;; Claim pending rewards
            (try! (claim-rewards pool-id))
            
            ;; Transfer STX back to user
            (try! (as-contract (stx-transfer? amount tx-sender user)))
            
            ;; Update user stake
            (let ((new-amount (- (get amount user-stake) amount)))
                (if (is-eq new-amount u0)
                    (map-delete user-stakes { user: user, pool-id: pool-id })
                    (map-set user-stakes { user: user, pool-id: pool-id }
                        (merge user-stake { amount: new-amount }))
                )
                
                ;; Update pool total
                (map-set farming-pools pool-id 
                    (merge pool-data { total-staked: (- (get total-staked pool-data) amount) }))
                
                (ok amount)
            )
        )
    )
)

;; Claim accumulated rewards
(define-public (claim-rewards (pool-id uint))
    (let ((user tx-sender)
          (pool-data (unwrap! (map-get? farming-pools pool-id) ERR_POOL_NOT_FOUND))
          (user-stake (unwrap! (map-get? user-stakes { user: user, pool-id: pool-id }) ERR_INSUFFICIENT_BALANCE)))
        
        ;; Update pool rewards
        (try! (update-pool-rewards pool-id))
        
        (let ((pool-rewards-data (unwrap-panic (map-get? pool-rewards pool-id)))
              (pending-rewards (calculate-pending-rewards user pool-id)))
            (asserts! (> pending-rewards u0) ERR_NO_REWARDS)
            
            ;; Transfer rewards (simplified - in practice would be reward tokens)
            (try! (as-contract (stx-transfer? pending-rewards tx-sender user)))
            
            ;; Update user reward debt
            (map-set user-stakes { user: user, pool-id: pool-id }
                (merge user-stake { 
                    reward-debt: (/ (* (get amount user-stake) (get accumulated-per-token pool-rewards-data)) u1000000),
                    last-claim-block: stacks-block-height
                }))
            
            (ok pending-rewards)
        )
    )
)

;; Update pool reward calculations
(define-private (update-pool-rewards (pool-id uint))
    (let ((pool-data (unwrap! (map-get? farming-pools pool-id) ERR_POOL_NOT_FOUND))
          (pool-rewards-data (unwrap! (map-get? pool-rewards pool-id) ERR_POOL_NOT_FOUND)))
        (if (and (get active pool-data) (> (get total-staked pool-data) u0))
            (let ((blocks-elapsed (- stacks-block-height (get last-reward-block pool-rewards-data)))
                  (reward-per-block (get reward-rate pool-data))
                  (total-rewards (* blocks-elapsed reward-per-block))
                  (reward-per-token (/ (* total-rewards u1000000) (get total-staked pool-data))))
                (map-set pool-rewards pool-id {
                    accumulated-per-token: (+ (get accumulated-per-token pool-rewards-data) reward-per-token),
                    last-reward-block: stacks-block-height,
                    total-rewards-distributed: (+ (get total-rewards-distributed pool-rewards-data) total-rewards)
                })
                (ok true)
            )
            (ok true)
        )
    )
)

;; Calculate pending rewards for a user
(define-private (calculate-pending-rewards (user principal) (pool-id uint))
    (match (map-get? user-stakes { user: user, pool-id: pool-id })
        user-stake (match (map-get? pool-rewards pool-id)
            pool-rewards-data (let ((user-reward (/ (* (get amount user-stake) (get accumulated-per-token pool-rewards-data)) u1000000)))
                                (if (> user-reward (get reward-debt user-stake))
                                    (- user-reward (get reward-debt user-stake))
                                    u0))
            u0)
        u0
    )
)

;; Admin function to deactivate pool
(define-public (deactivate-pool (pool-id uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        ;; Input validation
        (asserts! (> pool-id u0) ERR_INVALID_INPUT)
        (asserts! (< pool-id (var-get next-pool-id)) ERR_POOL_NOT_FOUND)
        
        (let ((pool-data (unwrap! (map-get? farming-pools pool-id) ERR_POOL_NOT_FOUND)))
            (map-set farming-pools pool-id (merge pool-data { active: false }))
            (ok true)
        )
    )
)

;; Read-only functions
(define-read-only (get-pool-info (pool-id uint))
    (map-get? farming-pools pool-id)
)

(define-read-only (get-user-stake (user principal) (pool-id uint))
    (map-get? user-stakes { user: user, pool-id: pool-id })
)

(define-read-only (get-pending-rewards (user principal) (pool-id uint))
    (calculate-pending-rewards user pool-id)
)

(define-read-only (get-pool-rewards (pool-id uint))
    (map-get? pool-rewards pool-id)
)
