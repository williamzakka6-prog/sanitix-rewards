;; SanitiX Hygiene Tracker Contract
;; Tracks hygiene activities and distributes token rewards

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u200))
(define-constant ERR_USER_NOT_FOUND (err u201))
(define-constant ERR_USER_ALREADY_EXISTS (err u202))
(define-constant ERR_INVALID_ACTIVITY_TYPE (err u203))
(define-constant ERR_INVALID_INPUT (err u204))
(define-constant ERR_DAILY_LIMIT_EXCEEDED (err u205))
(define-constant ERR_STREAK_NOT_AVAILABLE (err u206))
(define-constant ERR_REWARD_CALCULATION_ERROR (err u207))

;; Activity type constants
(define-constant ACTIVITY_HAND_WASHING u1)      ;; 10 STX per session
(define-constant ACTIVITY_HAND_SANITIZING u2)   ;; 5 STX per use
(define-constant ACTIVITY_MASK_USAGE u3)        ;; 15 STX per day
(define-constant ACTIVITY_TEMPERATURE_CHECK u4) ;; 10 STX per check
(define-constant ACTIVITY_WORKSPACE_CLEAN u5)   ;; 25 STX per cleaning
(define-constant ACTIVITY_EQUIPMENT_DISINFECT u6) ;; 30 STX per session
(define-constant ACTIVITY_HYGIENE_TRAINING u7)  ;; 50 STX per completion
(define-constant ACTIVITY_PROTOCOL_COMPLIANCE u8) ;; 20 STX per day

;; Reward amounts (in STX tokens)
(define-constant REWARD_HAND_WASHING u10)
(define-constant REWARD_HAND_SANITIZING u5)
(define-constant REWARD_MASK_USAGE u15)
(define-constant REWARD_TEMPERATURE_CHECK u10)
(define-constant REWARD_WORKSPACE_CLEAN u25)
(define-constant REWARD_EQUIPMENT_DISINFECT u30)
(define-constant REWARD_HYGIENE_TRAINING u50)
(define-constant REWARD_PROTOCOL_COMPLIANCE u20)

;; Daily activity limits
(define-constant DAILY_LIMIT_HAND_WASHING u20)
(define-constant DAILY_LIMIT_HAND_SANITIZING u30)
(define-constant DAILY_LIMIT_MASK_USAGE u1)
(define-constant DAILY_LIMIT_TEMPERATURE_CHECK u5)
(define-constant DAILY_LIMIT_WORKSPACE_CLEAN u10)
(define-constant DAILY_LIMIT_EQUIPMENT_DISINFECT u8)
(define-constant DAILY_LIMIT_HYGIENE_TRAINING u2)
(define-constant DAILY_LIMIT_PROTOCOL_COMPLIANCE u1)

;; Streak bonus multipliers
(define-constant STREAK_BONUS_THRESHOLD u7) ;; Week streak needed for bonus
(define-constant STREAK_BONUS_AMOUNT u50)   ;; Bonus STX for weekly streaks

;; Data structures
(define-map registered-users 
    principal 
    {
        name: (string-ascii 50),
        registration-date: uint,
        total-activities: uint,
        total-rewards: uint,
        current-streak: uint,
        last-activity-date: uint,
        achievement-level: uint
    }
)

;; Track daily activities per user
(define-map daily-activities
    { user: principal, date-block: uint, activity-type: uint }
    { count: uint, rewards-earned: uint }
)

;; Activity history log
(define-map activity-log
    { user: principal, activity-id: uint }
    {
        activity-type: uint,
        timestamp: uint,
        rewards-earned: uint,
        notes: (string-ascii 200)
    }
)

;; User streak tracking
(define-map streak-tracking
    principal
    {
        current-streak: uint,
        longest-streak: uint,
        last-streak-date: uint,
        streak-bonuses-claimed: uint
    }
)

;; Global stats
(define-data-var total-users uint u0)
(define-data-var total-activities-logged uint u0)
(define-data-var total-rewards-distributed uint u0)
(define-data-var next-activity-id uint u1)

;; Helper functions
(define-private (is-contract-owner)
    (is-eq tx-sender CONTRACT_OWNER)
)

(define-private (is-valid-activity-type (activity-type uint))
    (and (>= activity-type ACTIVITY_HAND_WASHING) 
         (<= activity-type ACTIVITY_PROTOCOL_COMPLIANCE))
)

(define-private (get-activity-reward (activity-type uint))
    (if (is-eq activity-type ACTIVITY_HAND_WASHING)
        REWARD_HAND_WASHING
        (if (is-eq activity-type ACTIVITY_HAND_SANITIZING)
            REWARD_HAND_SANITIZING
            (if (is-eq activity-type ACTIVITY_MASK_USAGE)
                REWARD_MASK_USAGE
                (if (is-eq activity-type ACTIVITY_TEMPERATURE_CHECK)
                    REWARD_TEMPERATURE_CHECK
                    (if (is-eq activity-type ACTIVITY_WORKSPACE_CLEAN)
                        REWARD_WORKSPACE_CLEAN
                        (if (is-eq activity-type ACTIVITY_EQUIPMENT_DISINFECT)
                            REWARD_EQUIPMENT_DISINFECT
                            (if (is-eq activity-type ACTIVITY_HYGIENE_TRAINING)
                                REWARD_HYGIENE_TRAINING
                                (if (is-eq activity-type ACTIVITY_PROTOCOL_COMPLIANCE)
                                    REWARD_PROTOCOL_COMPLIANCE
                                    u0
                                )
                            )
                        )
                    )
                )
            )
        )
    )
)

(define-private (get-daily-limit (activity-type uint))
    (if (is-eq activity-type ACTIVITY_HAND_WASHING)
        DAILY_LIMIT_HAND_WASHING
        (if (is-eq activity-type ACTIVITY_HAND_SANITIZING)
            DAILY_LIMIT_HAND_SANITIZING
            (if (is-eq activity-type ACTIVITY_MASK_USAGE)
                DAILY_LIMIT_MASK_USAGE
                (if (is-eq activity-type ACTIVITY_TEMPERATURE_CHECK)
                    DAILY_LIMIT_TEMPERATURE_CHECK
                    (if (is-eq activity-type ACTIVITY_WORKSPACE_CLEAN)
                        DAILY_LIMIT_WORKSPACE_CLEAN
                        (if (is-eq activity-type ACTIVITY_EQUIPMENT_DISINFECT)
                            DAILY_LIMIT_EQUIPMENT_DISINFECT
                            (if (is-eq activity-type ACTIVITY_HYGIENE_TRAINING)
                                DAILY_LIMIT_HYGIENE_TRAINING
                                (if (is-eq activity-type ACTIVITY_PROTOCOL_COMPLIANCE)
                                    DAILY_LIMIT_PROTOCOL_COMPLIANCE
                                    u0
                                )
                            )
                        )
                    )
                )
            )
        )
    )
)

(define-private (get-current-day-block)
    ;; Approximate day based on block height (144 blocks per day)
    (/ stacks-block-height u144)
)

(define-private (is-string-valid (str (string-ascii 50)))
    (> (len str) u0)
)

;; Public functions

;; Register a new user in the system
(define-public (register-user (user principal) (name (string-ascii 50)))
    (begin
        (asserts! (is-contract-owner) ERR_NOT_AUTHORIZED)
        (asserts! (is-string-valid name) ERR_INVALID_INPUT)
        (asserts! (is-none (map-get? registered-users user)) ERR_USER_ALREADY_EXISTS)
        
        ;; Register user
        (map-set registered-users user {
            name: name,
            registration-date: stacks-block-height,
            total-activities: u0,
            total-rewards: u0,
            current-streak: u0,
            last-activity-date: u0,
            achievement-level: u1
        })
        
        ;; Initialize streak tracking
        (map-set streak-tracking user {
            current-streak: u0,
            longest-streak: u0,
            last-streak-date: u0,
            streak-bonuses-claimed: u0
        })
        
        ;; Update global stats
        (var-set total-users (+ (var-get total-users) u1))
        
        (print {
            event: "user-registered",
            user: user,
            name: name,
            registration-date: stacks-block-height
        })
        
        (ok user)
    )
)

;; Log a hygiene activity and earn rewards
(define-public (log-activity (activity-type uint) (notes (string-ascii 200)))
    (begin
        (asserts! (is-valid-activity-type activity-type) ERR_INVALID_ACTIVITY_TYPE)
        
        ;; Check if user is registered
        (let ((user-data (unwrap! (map-get? registered-users tx-sender) ERR_USER_NOT_FOUND))
              (current-day (get-current-day-block))
              (activity-key { user: tx-sender, date-block: current-day, activity-type: activity-type })
              (current-activity (default-to { count: u0, rewards-earned: u0 } 
                                           (map-get? daily-activities activity-key)))
              (daily-limit (get-daily-limit activity-type))
              (reward-amount (get-activity-reward activity-type)))
            
            ;; Check daily limit
            (asserts! (< (get count current-activity) daily-limit) ERR_DAILY_LIMIT_EXCEEDED)
            
            ;; Update daily activity count
            (map-set daily-activities activity-key {
                count: (+ (get count current-activity) u1),
                rewards-earned: (+ (get rewards-earned current-activity) reward-amount)
            })
            
            ;; Log activity in history
            (let ((activity-id (var-get next-activity-id)))
                (map-set activity-log 
                    { user: tx-sender, activity-id: activity-id }
                    {
                        activity-type: activity-type,
                        timestamp: stacks-block-height,
                        rewards-earned: reward-amount,
                        notes: notes
                    }
                )
                (var-set next-activity-id (+ activity-id u1))
            )
            
            ;; Update user stats
            (let ((new-total-activities (+ (get total-activities user-data) u1))
                  (new-total-rewards (+ (get total-rewards user-data) reward-amount))
                  (new-achievement-level (+ u1 (/ new-total-activities u100))))
                
                (map-set registered-users tx-sender 
                    (merge user-data {
                        total-activities: new-total-activities,
                        total-rewards: new-total-rewards,
                        last-activity-date: current-day,
                        achievement-level: new-achievement-level
                    })
                )
            )
            
            ;; Update streak if applicable
            (let ((streak-data (unwrap! (map-get? streak-tracking tx-sender) ERR_USER_NOT_FOUND)))
                (if (is-eq (+ (get last-streak-date streak-data) u1) current-day)
                    ;; Continue streak
                    (let ((new-streak (+ (get current-streak streak-data) u1)))
                        (map-set streak-tracking tx-sender 
                            (merge streak-data {
                                current-streak: new-streak,
                                longest-streak: (if (> new-streak (get longest-streak streak-data))
                                                  new-streak
                                                  (get longest-streak streak-data)),
                                last-streak-date: current-day
                            })
                        )
                    )
                    ;; Start new streak or continue if same day
                    (if (is-eq (get last-streak-date streak-data) current-day)
                        true ;; Same day, no change to streak
                        (map-set streak-tracking tx-sender 
                            (merge streak-data {
                                current-streak: u1,
                                last-streak-date: current-day
                            })
                        )
                    )
                )
            )
            
            ;; Update global stats
            (var-set total-activities-logged (+ (var-get total-activities-logged) u1))
            (var-set total-rewards-distributed (+ (var-get total-rewards-distributed) reward-amount))
            
            (print {
                event: "activity-logged",
                user: tx-sender,
                activity-type: activity-type,
                reward-amount: reward-amount,
                daily-count: (+ (get count current-activity) u1),
                timestamp: stacks-block-height,
                notes: notes
            })
            
            (ok reward-amount)
        )
    )
)

;; Claim streak bonus rewards
(define-public (claim-streak-bonus)
    (begin
        (let ((user-data (unwrap! (map-get? registered-users tx-sender) ERR_USER_NOT_FOUND))
              (streak-data (unwrap! (map-get? streak-tracking tx-sender) ERR_USER_NOT_FOUND))
              (current-streak (get current-streak streak-data)))
            
            ;; Check if eligible for streak bonus
            (asserts! (>= current-streak STREAK_BONUS_THRESHOLD) ERR_STREAK_NOT_AVAILABLE)
            
            ;; Calculate bonus (multiples of 7 days)
            (let ((bonus-weeks (/ current-streak STREAK_BONUS_THRESHOLD))
                  (bonus-amount (* bonus-weeks STREAK_BONUS_AMOUNT)))
                
                ;; Update streak bonuses claimed
                (map-set streak-tracking tx-sender 
                    (merge streak-data {
                        streak-bonuses-claimed: (+ (get streak-bonuses-claimed streak-data) bonus-amount)
                    })
                )
                
                ;; Update user total rewards
                (map-set registered-users tx-sender 
                    (merge user-data {
                        total-rewards: (+ (get total-rewards user-data) bonus-amount)
                    })
                )
                
                ;; Update global stats
                (var-set total-rewards-distributed (+ (var-get total-rewards-distributed) bonus-amount))
                
                (print {
                    event: "streak-bonus-claimed",
                    user: tx-sender,
                    streak-length: current-streak,
                    bonus-weeks: bonus-weeks,
                    bonus-amount: bonus-amount
                })
                
                (ok bonus-amount)
            )
        )
    )
)

;; Admin function to manually award bonus rewards
(define-public (award-bonus-reward (user principal) (bonus-amount uint) (reason (string-ascii 100)))
    (begin
        (asserts! (is-contract-owner) ERR_NOT_AUTHORIZED)
        
        (let ((user-data (unwrap! (map-get? registered-users user) ERR_USER_NOT_FOUND)))
            (map-set registered-users user 
                (merge user-data {
                    total-rewards: (+ (get total-rewards user-data) bonus-amount)
                })
            )
            
            (var-set total-rewards-distributed (+ (var-get total-rewards-distributed) bonus-amount))
            
            (print {
                event: "bonus-reward-awarded",
                user: user,
                bonus-amount: bonus-amount,
                reason: reason,
                admin: tx-sender
            })
            
            (ok bonus-amount)
        )
    )
)

;; Read-only functions

;; Get user information
(define-read-only (get-user-info (user principal))
    (map-get? registered-users user)
)

;; Get user streak information
(define-read-only (get-user-streak-info (user principal))
    (map-get? streak-tracking user)
)

;; Get daily activity count for user and activity type
(define-read-only (get-daily-activity-count (user principal) (activity-type uint))
    (let ((current-day (get-current-day-block)))
        (map-get? daily-activities { user: user, date-block: current-day, activity-type: activity-type })
    )
)

;; Get activity history entry
(define-read-only (get-activity-history (user principal) (activity-id uint))
    (map-get? activity-log { user: user, activity-id: activity-id })
)

;; Get system statistics
(define-read-only (get-system-stats)
    {
        total-users: (var-get total-users),
        total-activities-logged: (var-get total-activities-logged),
        total-rewards-distributed: (var-get total-rewards-distributed),
        next-activity-id: (var-get next-activity-id)
    }
)

;; Check if user can earn reward for activity type today
(define-read-only (can-earn-reward-today (user principal) (activity-type uint))
    (let ((current-day (get-current-day-block))
          (current-activity (default-to { count: u0, rewards-earned: u0 } 
                                        (map-get? daily-activities 
                                               { user: user, date-block: current-day, activity-type: activity-type })))
          (daily-limit (get-daily-limit activity-type)))
        (< (get count current-activity) daily-limit)
    )
)

;; Get activity type name
(define-read-only (get-activity-name (activity-type uint))
    (if (is-eq activity-type ACTIVITY_HAND_WASHING)
        "Hand Washing"
        (if (is-eq activity-type ACTIVITY_HAND_SANITIZING)
            "Hand Sanitizing"
            (if (is-eq activity-type ACTIVITY_MASK_USAGE)
                "Mask Usage"
                (if (is-eq activity-type ACTIVITY_TEMPERATURE_CHECK)
                    "Temperature Check"
                    (if (is-eq activity-type ACTIVITY_WORKSPACE_CLEAN)
                        "Workspace Cleaning"
                        (if (is-eq activity-type ACTIVITY_EQUIPMENT_DISINFECT)
                            "Equipment Disinfection"
                            (if (is-eq activity-type ACTIVITY_HYGIENE_TRAINING)
                                "Hygiene Training"
                                (if (is-eq activity-type ACTIVITY_PROTOCOL_COMPLIANCE)
                                    "Protocol Compliance"
                                    "Unknown Activity"
                                )
                            )
                        )
                    )
                )
            )
        )
    )
)

;; Get reward amount for activity type
(define-read-only (get-reward-amount (activity-type uint))
    (get-activity-reward activity-type)
)

;; Get contract owner
(define-read-only (get-contract-owner)
    CONTRACT_OWNER
)

;; title: hygiene-tracker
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

