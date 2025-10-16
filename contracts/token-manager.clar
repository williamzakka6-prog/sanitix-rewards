;; SanitiX Token Manager Contract
;; Manages SanitiX tokens, balances, transfers, and supply

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant TOKEN_NAME "SanitiX")
(define-constant TOKEN_SYMBOL "STX")
(define-constant TOKEN_DECIMALS u6)
(define-constant MAX_SUPPLY u1000000000) ;; 1 billion STX tokens max

;; Error constants
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_INSUFFICIENT_BALANCE (err u101))
(define-constant ERR_INVALID_AMOUNT (err u102))
(define-constant ERR_MAX_SUPPLY_EXCEEDED (err u103))
(define-constant ERR_INVALID_RECIPIENT (err u104))
(define-constant ERR_SELF_TRANSFER (err u105))
(define-constant ERR_ZERO_AMOUNT (err u106))

;; Data variables
(define-data-var total-supply uint u0)
(define-data-var contract-admin principal CONTRACT_OWNER)

;; Maps
(define-map token-balances principal uint)
(define-map transfer-history 
    { from: principal, to: principal, block: uint } 
    { amount: uint, timestamp: uint }
)
(define-map daily-mint-limits principal { amount: uint, last-mint-block: uint })

;; Track token holders count
(define-data-var total-holders uint u0)

;; Private functions
(define-private (is-contract-admin)
    (is-eq tx-sender (var-get contract-admin))
)

(define-private (is-valid-amount (amount uint))
    (> amount u0)
)

(define-private (has-sufficient-balance (user principal) (amount uint))
    (>= (get-balance user) amount)
)

(define-private (increment-holder-count)
    (var-set total-holders (+ (var-get total-holders) u1))
)

(define-private (update-balance (user principal) (new-balance uint))
    (begin
        ;; If this is a new holder (balance was 0), increment count
        (if (is-eq (get-balance user) u0)
            (increment-holder-count)
            true
        )
        (map-set token-balances user new-balance)
    )
)

;; Public functions

;; Initialize the contract with initial supply (only admin)
(define-public (initialize-supply (initial-supply uint))
    (begin
        (asserts! (is-contract-admin) ERR_NOT_AUTHORIZED)
        (asserts! (is-valid-amount initial-supply) ERR_INVALID_AMOUNT)
        (asserts! (<= initial-supply MAX_SUPPLY) ERR_MAX_SUPPLY_EXCEEDED)
        (asserts! (is-eq (var-get total-supply) u0) ERR_NOT_AUTHORIZED) ;; Can only initialize once
        
        ;; Set total supply and give initial tokens to contract owner
        (var-set total-supply initial-supply)
        (update-balance CONTRACT_OWNER initial-supply)
        
        (print {
            event: "supply-initialized",
            initial-supply: initial-supply,
            owner: CONTRACT_OWNER,
            block: stacks-block-height
        })
        
        (ok initial-supply)
    )
)

;; Mint new tokens (only admin, with daily limits)
(define-public (mint-tokens (recipient principal) (amount uint))
    (begin
        (asserts! (is-contract-admin) ERR_NOT_AUTHORIZED)
        (asserts! (is-valid-amount amount) ERR_INVALID_AMOUNT)
        (asserts! (<= (+ (var-get total-supply) amount) MAX_SUPPLY) ERR_MAX_SUPPLY_EXCEEDED)
        
        ;; Check daily minting limits for recipient (prevent abuse)
        (let ((current-limit (default-to { amount: u0, last-mint-block: u0 } 
                                        (map-get? daily-mint-limits recipient)))
              (blocks-per-day u144)) ;; Approximately 144 blocks per day
            
            ;; Reset daily limit if it's a new day
            (let ((daily-limit (if (> stacks-block-height 
                                     (+ (get last-mint-block current-limit) blocks-per-day))
                                  { amount: u0, last-mint-block: stacks-block-height }
                                  current-limit))
                  (max-daily-mint u10000)) ;; Max 10,000 tokens per recipient per day
                
                (asserts! (<= (+ (get amount daily-limit) amount) max-daily-mint) ERR_INVALID_AMOUNT)
                
                ;; Update daily mint tracking
                (map-set daily-mint-limits recipient {
                    amount: (+ (get amount daily-limit) amount),
                    last-mint-block: stacks-block-height
                })
                
                ;; Mint tokens
                (let ((current-balance (get-balance recipient))
                      (new-balance (+ current-balance amount)))
                    
                    (update-balance recipient new-balance)
                    (var-set total-supply (+ (var-get total-supply) amount))
                    
                    (print {
                        event: "tokens-minted",
                        recipient: recipient,
                        amount: amount,
                        new-balance: new-balance,
                        total-supply: (var-get total-supply),
                        block: stacks-block-height
                    })
                    
                    (ok amount)
                )
            )
        )
    )
)

;; Transfer tokens between users
(define-public (transfer (recipient principal) (amount uint))
    (begin
        (asserts! (is-valid-amount amount) ERR_ZERO_AMOUNT)
        (asserts! (not (is-eq tx-sender recipient)) ERR_SELF_TRANSFER)
        (asserts! (has-sufficient-balance tx-sender amount) ERR_INSUFFICIENT_BALANCE)
        
        (let ((sender-balance (get-balance tx-sender))
              (recipient-balance (get-balance recipient))
              (new-sender-balance (- sender-balance amount))
              (new-recipient-balance (+ recipient-balance amount)))
            
            ;; Update balances
            (map-set token-balances tx-sender new-sender-balance)
            (update-balance recipient new-recipient-balance)
            
            ;; Record transfer history
            (map-set transfer-history 
                { from: tx-sender, to: recipient, block: stacks-block-height }
                { amount: amount, timestamp: stacks-block-height }
            )
            
            (print {
                event: "tokens-transferred",
                from: tx-sender,
                to: recipient,
                amount: amount,
                sender-new-balance: new-sender-balance,
                recipient-new-balance: new-recipient-balance,
                block: stacks-block-height
            })
            
            (ok amount)
        )
    )
)

;; Burn tokens from sender's balance
(define-public (burn-tokens (amount uint))
    (begin
        (asserts! (is-valid-amount amount) ERR_ZERO_AMOUNT)
        (asserts! (has-sufficient-balance tx-sender amount) ERR_INSUFFICIENT_BALANCE)
        
        (let ((current-balance (get-balance tx-sender))
              (new-balance (- current-balance amount)))
            
            (map-set token-balances tx-sender new-balance)
            (var-set total-supply (- (var-get total-supply) amount))
            
            (print {
                event: "tokens-burned",
                user: tx-sender,
                amount: amount,
                new-balance: new-balance,
                new-total-supply: (var-get total-supply),
                block: stacks-block-height
            })
            
            (ok amount)
        )
    )
)

;; Admin function to burn tokens from any account (for compliance)
(define-public (admin-burn-tokens (user principal) (amount uint))
    (begin
        (asserts! (is-contract-admin) ERR_NOT_AUTHORIZED)
        (asserts! (is-valid-amount amount) ERR_ZERO_AMOUNT)
        (asserts! (has-sufficient-balance user amount) ERR_INSUFFICIENT_BALANCE)
        
        (let ((current-balance (get-balance user))
              (new-balance (- current-balance amount)))
            
            (map-set token-balances user new-balance)
            (var-set total-supply (- (var-get total-supply) amount))
            
            (print {
                event: "admin-tokens-burned",
                user: user,
                amount: amount,
                admin: tx-sender,
                new-balance: new-balance,
                new-total-supply: (var-get total-supply),
                block: stacks-block-height
            })
            
            (ok amount)
        )
    )
)

;; Change contract admin (only current admin)
(define-public (set-admin (new-admin principal))
    (begin
        (asserts! (is-contract-admin) ERR_NOT_AUTHORIZED)
        (asserts! (not (is-eq new-admin (var-get contract-admin))) ERR_INVALID_RECIPIENT)
        
        (let ((old-admin (var-get contract-admin)))
            (var-set contract-admin new-admin)
            
            (print {
                event: "admin-changed",
                old-admin: old-admin,
                new-admin: new-admin,
                block: stacks-block-height
            })
            
            (ok new-admin)
        )
    )
)

;; Read-only functions

;; Get token balance for a user
(define-read-only (get-balance (user principal))
    (default-to u0 (map-get? token-balances user))
)

;; Get total supply
(define-read-only (get-total-supply)
    (var-get total-supply)
)

;; Get token information
(define-read-only (get-token-info)
    {
        name: TOKEN_NAME,
        symbol: TOKEN_SYMBOL,
        decimals: TOKEN_DECIMALS,
        total-supply: (var-get total-supply),
        max-supply: MAX_SUPPLY,
        total-holders: (var-get total-holders)
    }
)

;; Get contract admin
(define-read-only (get-admin)
    (var-get contract-admin)
)

;; Get transfer history
(define-read-only (get-transfer-history (from principal) (to principal) (block uint))
    (map-get? transfer-history { from: from, to: to, block: block })
)

;; Get daily mint limit info for user
(define-read-only (get-daily-mint-info (user principal))
    (map-get? daily-mint-limits user)
)

;; Check if user has sufficient balance
(define-read-only (has-balance (user principal) (amount uint))
    (>= (get-balance user) amount)
)

;; Get remaining mintable supply
(define-read-only (get-remaining-mintable-supply)
    (- MAX_SUPPLY (var-get total-supply))
)

;; title: token-manager
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

