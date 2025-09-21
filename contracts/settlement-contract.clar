;; Settlement Contract
;; Handles settlement, payment processing, and dispute resolution for crop futures
;; Manages the final stage of contract lifecycle including delivery confirmation

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u200))
(define-constant ERR-NOT-AUTHORIZED (err u201))
(define-constant ERR-INVALID-AMOUNT (err u202))
(define-constant ERR-CONTRACT-NOT-FOUND (err u203))
(define-constant ERR-SETTLEMENT-NOT-READY (err u204))
(define-constant ERR-ALREADY-SETTLED (err u205))
(define-constant ERR-DISPUTE-PERIOD-EXPIRED (err u206))
(define-constant ERR-QUALITY-REJECTED (err u207))
(define-constant ERR-INSUFFICIENT-FUNDS (err u208))
(define-constant ERR-DELIVERY-NOT_CONFIRMED (err u209))
(define-constant ERR-INVALID-RATING (err u210))

;; Settlement parameters
(define-constant SETTLEMENT-WINDOW u604800) ;; 7 days in seconds
(define-constant DISPUTE-PERIOD u259200) ;; 3 days in seconds
(define-constant QUALITY-PENALTY-RATE u5) ;; 5% penalty for quality issues
(define-constant LATE-DELIVERY-PENALTY u3) ;; 3% penalty for late delivery
(define-constant ARBITRATION-FEE u50000) ;; Fixed arbitration fee in micro-STX

;; Settlement status enumeration
(define-constant SETTLEMENT-PENDING u1)
(define-constant SETTLEMENT-COMPLETED u2)
(define-constant SETTLEMENT-DISPUTED u3)
(define-constant SETTLEMENT-CANCELLED u4)
(define-constant SETTLEMENT-ARBITRATED u5)

;; Quality ratings
(define-constant QUALITY-EXCELLENT u5)
(define-constant QUALITY-GOOD u4)
(define-constant QUALITY-FAIR u3)
(define-constant QUALITY-POOR u2)
(define-constant QUALITY-REJECTED u1)

;; Data Variables
(define-data-var settlement-paused bool false)
(define-data-var total-settlements uint u0)
(define-data-var total-disputes uint u0)
(define-data-var arbitration-treasury uint u0)
(define-data-var next-dispute-id uint u1)

;; Data Maps

;; Settlement records
(define-map settlements
    { contract-id: uint }
    {
        farmer: principal,
        buyer: principal,
        contract-value: uint,
        farmer-collateral: uint,
        buyer-collateral: uint,
        delivery-confirmed: bool,
        quality-rating: uint,
        quality-confirmed-by-buyer: bool,
        settlement-status: uint,
        settlement-date: uint,
        penalties-applied: uint,
        final-payment: uint,
        dispute-raised: bool,
        dispute-id: (optional uint)
    }
)

;; Quality assessments
(define-map quality-assessments
    { contract-id: uint }
    {
        farmer-rating: uint,
        buyer-rating: uint,
        third-party-rating: (optional uint),
        assessment-notes: (string-ascii 256),
        assessment-date: uint,
        photos-hash: (optional (string-ascii 64)),
        verified: bool
    }
)

;; Dispute records
(define-map disputes
    { dispute-id: uint }
    {
        contract-id: uint,
        raised-by: principal,
        dispute-type: uint, ;; 1=quality, 2=delivery, 3=payment, 4=other
        description: (string-ascii 512),
        evidence-hash: (optional (string-ascii 64)),
        raised-at: uint,
        status: uint, ;; 1=open, 2=resolved, 3=escalated
        resolution: (optional (string-ascii 256)),
        resolved-by: (optional principal),
        resolved-at: (optional uint)
    }
)

;; Payment schedules for different contract types
(define-map payment-schedules
    { contract-id: uint }
    {
        advance-payment: uint, ;; Percentage paid upfront
        delivery-payment: uint, ;; Percentage paid on delivery
        quality-payment: uint, ;; Percentage paid after quality confirmation
        advance-paid: bool,
        delivery-paid: bool,
        quality-paid: bool
    }
)

;; Escrow balances
(define-map escrow-balances
    { contract-id: uint }
    {
        farmer-balance: uint,
        buyer-balance: uint,
        contract-balance: uint,
        total-locked: uint
    }
)

;; Rating and feedback system
(define-map user-ratings
    { contract-id: uint, user: principal }
    {
        rating: uint, ;; 1-5 stars
        feedback: (string-ascii 256),
        rating-date: uint,
        verified-transaction: bool
    }
)

;; Insurance claims (optional integration)
(define-map insurance-claims
    { contract-id: uint }
    {
        claim-type: uint, ;; 1=weather, 2=pest, 3=disease, 4=other
        claim-amount: uint,
        filed-date: uint,
        status: uint, ;; 1=filed, 2=approved, 3=rejected, 4=paid
        payout-amount: uint
    }
)

;; Private Functions

;; Calculate penalties based on delivery and quality issues
(define-private (calculate-penalties (contract-value uint) (quality-rating uint) (late-delivery bool))
    (let
        (
            (quality-penalty (if (< quality-rating QUALITY-FAIR)
                (/ (* contract-value QUALITY-PENALTY-RATE) u100)
                u0
            ))
            (delivery-penalty (if late-delivery
                (/ (* contract-value LATE-DELIVERY-PENALTY) u100)
                u0
            ))
        )
        (+ quality-penalty delivery-penalty)
    )
)

;; Calculate final payment after penalties
(define-private (calculate-final-payment (contract-value uint) (penalties uint))
    (if (> penalties contract-value)
        u0
        (- contract-value penalties)
    )
)

;; Validate quality rating
(define-private (is-valid-quality-rating (rating uint))
    (and (>= rating u1) (<= rating u5))
)

;; Check if settlement window is still open
(define-private (is-settlement-window-open (delivery-date uint))
    (<= stacks-block-height (+ delivery-date SETTLEMENT-WINDOW))
)

;; Check if dispute period is still open
(define-private (is-dispute-period-open (settlement-date uint))
    (<= stacks-block-height (+ settlement-date DISPUTE-PERIOD))
)

;; Process payment distribution
(define-private (distribute-payment (contract-id uint) (farmer principal) (buyer principal) (payment-amount uint) (farmer-collateral uint) (buyer-collateral uint))
    (begin
        ;; Pay farmer
        (try! (as-contract (stx-transfer? payment-amount tx-sender farmer)))
        
        ;; Return collaterals
        (try! (as-contract (stx-transfer? farmer-collateral tx-sender farmer)))
        (try! (as-contract (stx-transfer? buyer-collateral tx-sender buyer)))
        
        (ok true)
    )
)

;; Public Functions

;; Initialize settlement for a completed futures contract
(define-public (initiate-settlement 
    (contract-id uint)
    (farmer principal)
    (buyer principal)
    (contract-value uint)
    (farmer-collateral uint)
    (buyer-collateral uint)
)
    (begin
        (asserts! (not (var-get settlement-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (is-none (map-get? settlements { contract-id: contract-id })) ERR-ALREADY-SETTLED)
        
        ;; Create settlement record
        (map-set settlements
            { contract-id: contract-id }
            {
                farmer: farmer,
                buyer: buyer,
                contract-value: contract-value,
                farmer-collateral: farmer-collateral,
                buyer-collateral: buyer-collateral,
                delivery-confirmed: false,
                quality-rating: u0,
                quality-confirmed-by-buyer: false,
                settlement-status: SETTLEMENT-PENDING,
                settlement-date: u0,
                penalties-applied: u0,
                final-payment: u0,
                dispute-raised: false,
                dispute-id: none
            }
        )
        
        ;; Initialize escrow balance
        (map-set escrow-balances
            { contract-id: contract-id }
            {
                farmer-balance: farmer-collateral,
                buyer-balance: buyer-collateral,
                contract-balance: contract-value,
                total-locked: (+ farmer-collateral (+ buyer-collateral contract-value))
            }
        )
        
        ;; Set default payment schedule (can be customized)
        (map-set payment-schedules
            { contract-id: contract-id }
            {
                advance-payment: u20, ;; 20% advance
                delivery-payment: u60, ;; 60% on delivery
                quality-payment: u20, ;; 20% after quality confirmation
                advance-paid: false,
                delivery-paid: false,
                quality-paid: false
            }
        )
        
        (ok true)
    )
)

;; Confirm delivery (called by farmer)
(define-public (confirm-delivery (contract-id uint))
    (let
        (
            (settlement (unwrap! (map-get? settlements { contract-id: contract-id }) ERR-CONTRACT-NOT-FOUND))
        )
        (asserts! (not (var-get settlement-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq tx-sender (get farmer settlement)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get settlement-status settlement) SETTLEMENT-PENDING) ERR-SETTLEMENT-NOT-READY)
        
        ;; Update settlement with delivery confirmation
        (map-set settlements
            { contract-id: contract-id }
            (merge settlement { delivery-confirmed: true })
        )
        
        (ok true)
    )
)

;; Submit quality assessment (can be called by farmer, buyer, or third party)
(define-public (submit-quality-assessment
    (contract-id uint)
    (quality-rating uint)
    (assessment-notes (string-ascii 256))
    (photos-hash (optional (string-ascii 64)))
)
    (let
        (
            (settlement (unwrap! (map-get? settlements { contract-id: contract-id }) ERR-CONTRACT-NOT-FOUND))
            (existing-assessment (map-get? quality-assessments { contract-id: contract-id }))
        )
        (asserts! (not (var-get settlement-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (is-valid-quality-rating quality-rating) ERR-INVALID-RATING)
        (asserts! (get delivery-confirmed settlement) ERR-DELIVERY-NOT_CONFIRMED)
        
        (match existing-assessment
            assessment
                ;; Update existing assessment
                (if (is-eq tx-sender (get farmer settlement))
                    (map-set quality-assessments
                        { contract-id: contract-id }
                        (merge assessment {
                            farmer-rating: quality-rating,
                            assessment-notes: assessment-notes,
                            photos-hash: photos-hash,
                            assessment-date: stacks-block-height
                        })
                    )
                    (if (is-eq tx-sender (get buyer settlement))
                        (map-set quality-assessments
                            { contract-id: contract-id }
                            (merge assessment {
                                buyer-rating: quality-rating,
                                assessment-notes: assessment-notes,
                                photos-hash: photos-hash,
                                assessment-date: stacks-block-height
                            })
                        )
                        ;; Third party assessment
                        (map-set quality-assessments
                            { contract-id: contract-id }
                            (merge assessment {
                                third-party-rating: (some quality-rating),
                                assessment-notes: assessment-notes,
                                photos-hash: photos-hash,
                                verified: true,
                                assessment-date: stacks-block-height
                            })
                        )
                    )
                )
            ;; Create new assessment
            (if (is-eq tx-sender (get farmer settlement))
                (map-set quality-assessments
                    { contract-id: contract-id }
                    {
                        farmer-rating: quality-rating,
                        buyer-rating: u0,
                        third-party-rating: none,
                        assessment-notes: assessment-notes,
                        assessment-date: stacks-block-height,
                        photos-hash: photos-hash,
                        verified: false
                    }
                )
                (if (is-eq tx-sender (get buyer settlement))
                    (map-set quality-assessments
                        { contract-id: contract-id }
                        {
                            farmer-rating: u0,
                            buyer-rating: quality-rating,
                            third-party-rating: none,
                            assessment-notes: assessment-notes,
                            assessment-date: stacks-block-height,
                            photos-hash: photos-hash,
                            verified: false
                        }
                    )
                    ;; Third party initial assessment
                    (map-set quality-assessments
                        { contract-id: contract-id }
                        {
                            farmer-rating: u0,
                            buyer-rating: u0,
                            third-party-rating: (some quality-rating),
                            assessment-notes: assessment-notes,
                            assessment-date: stacks-block-height,
                            photos-hash: photos-hash,
                            verified: true
                        }
                    )
                )
            )
        )
        
        (ok true)
    )
)

;; Complete settlement with final payments
(define-public (complete-settlement (contract-id uint))
    (let
        (
            (settlement (unwrap! (map-get? settlements { contract-id: contract-id }) ERR-CONTRACT-NOT-FOUND))
            (assessment (map-get? quality-assessments { contract-id: contract-id }))
            (escrow (unwrap! (map-get? escrow-balances { contract-id: contract-id }) ERR-CONTRACT-NOT-FOUND))
            
            ;; Determine final quality rating (prefer third-party, then buyer, then farmer)
            (final-quality-rating 
                (match assessment
                    assess
                        (match (get third-party-rating assess)
                            third-party third-party
                            (if (> (get buyer-rating assess) u0)
                                (get buyer-rating assess)
                                (if (> (get farmer-rating assess) u0)
                                    (get farmer-rating assess)
                                    QUALITY-GOOD ;; Default to good quality
                                )
                            )
                        )
                    QUALITY-GOOD ;; Default if no assessment
                )
            )
            
            (penalties (calculate-penalties (get contract-value settlement) final-quality-rating false))
            (final-payment (calculate-final-payment (get contract-value settlement) penalties))
        )
        (asserts! (not (var-get settlement-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (get delivery-confirmed settlement) ERR-DELIVERY-NOT_CONFIRMED)
        (asserts! (is-eq (get settlement-status settlement) SETTLEMENT-PENDING) ERR-ALREADY-SETTLED)
        (asserts! (or (is-eq tx-sender (get farmer settlement)) (is-eq tx-sender (get buyer settlement))) ERR-NOT-AUTHORIZED)
        
        ;; Process payments
        (try! (distribute-payment 
            contract-id 
            (get farmer settlement) 
            (get buyer settlement) 
            final-payment 
            (get farmer-collateral settlement) 
            (get buyer-collateral settlement)
        ))
        
        ;; Update settlement status
        (map-set settlements
            { contract-id: contract-id }
            (merge settlement {
                settlement-status: SETTLEMENT-COMPLETED,
                settlement-date: stacks-block-height,
                penalties-applied: penalties,
                final-payment: final-payment,
                quality-rating: final-quality-rating
            })
        )
        
        ;; Update counters
        (var-set total-settlements (+ (var-get total-settlements) u1))
        
        (ok true)
    )
)

;; Raise a dispute
(define-public (raise-dispute
    (contract-id uint)
    (dispute-type uint)
    (description (string-ascii 512))
    (evidence-hash (optional (string-ascii 64)))
)
    (let
        (
            (settlement (unwrap! (map-get? settlements { contract-id: contract-id }) ERR-CONTRACT-NOT-FOUND))
            (dispute-id (var-get next-dispute-id))
        )
        (asserts! (not (var-get settlement-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (or (is-eq tx-sender (get farmer settlement)) (is-eq tx-sender (get buyer settlement))) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get settlement-status settlement) SETTLEMENT-PENDING) ERR-ALREADY-SETTLED)
        
        ;; Create dispute record
        (map-set disputes
            { dispute-id: dispute-id }
            {
                contract-id: contract-id,
                raised-by: tx-sender,
                dispute-type: dispute-type,
                description: description,
                evidence-hash: evidence-hash,
                raised-at: stacks-block-height,
                status: u1, ;; Open
                resolution: none,
                resolved-by: none,
                resolved-at: none
            }
        )
        
        ;; Update settlement with dispute information
        (map-set settlements
            { contract-id: contract-id }
            (merge settlement {
                dispute-raised: true,
                dispute-id: (some dispute-id),
                settlement-status: SETTLEMENT-DISPUTED
            })
        )
        
        ;; Update counters
        (var-set next-dispute-id (+ dispute-id u1))
        (var-set total-disputes (+ (var-get total-disputes) u1))
        
        (ok dispute-id)
    )
)

;; Submit rating and feedback
(define-public (submit-rating
    (contract-id uint)
    (rating uint)
    (feedback (string-ascii 256))
)
    (let
        (
            (settlement (unwrap! (map-get? settlements { contract-id: contract-id }) ERR-CONTRACT-NOT-FOUND))
        )
        (asserts! (not (var-get settlement-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (or (is-eq tx-sender (get farmer settlement)) (is-eq tx-sender (get buyer settlement))) ERR-NOT-AUTHORIZED)
        (asserts! (and (>= rating u1) (<= rating u5)) ERR-INVALID-RATING)
        (asserts! (is-eq (get settlement-status settlement) SETTLEMENT-COMPLETED) ERR-SETTLEMENT-NOT-READY)
        
        ;; Record rating
        (map-set user-ratings
            { contract-id: contract-id, user: tx-sender }
            {
                rating: rating,
                feedback: feedback,
                rating-date: stacks-block-height,
                verified-transaction: true
            }
        )
        
        (ok true)
    )
)

;; Emergency pause (owner only)
(define-public (toggle-settlement-pause)
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (var-set settlement-paused (not (var-get settlement-paused)))
        (ok (var-get settlement-paused))
    )
)

;; Read-only Functions

;; Get settlement details
(define-read-only (get-settlement (contract-id uint))
    (map-get? settlements { contract-id: contract-id })
)

;; Get quality assessment
(define-read-only (get-quality-assessment (contract-id uint))
    (map-get? quality-assessments { contract-id: contract-id })
)

;; Get dispute details
(define-read-only (get-dispute (dispute-id uint))
    (map-get? disputes { dispute-id: dispute-id })
)

;; Get user rating
(define-read-only (get-user-rating (contract-id uint) (user principal))
    (map-get? user-ratings { contract-id: contract-id, user: user })
)

;; Get escrow balance
(define-read-only (get-escrow-balance (contract-id uint))
    (map-get? escrow-balances { contract-id: contract-id })
)

;; Get settlement statistics
(define-read-only (get-settlement-stats)
    {
        total-settlements: (var-get total-settlements),
        total-disputes: (var-get total-disputes),
        arbitration-treasury: (var-get arbitration-treasury),
        is-paused: (var-get settlement-paused)
    }
)

;; Check if settlement is paused
(define-read-only (is-settlement-paused)
    (var-get settlement-paused)
)
