;; Crop Futures Manager Contract
;; Manages crop futures contracts for smallholder farmers
;; Handles contract creation, matching, and lifecycle management

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-AUTHORIZED (err u101))
(define-constant ERR-INVALID-AMOUNT (err u102))
(define-constant ERR-INVALID-DATE (err u103))
(define-constant ERR-CONTRACT-NOT-FOUND (err u104))
(define-constant ERR-CONTRACT-EXPIRED (err u105))
(define-constant ERR-CONTRACT-ALREADY-MATCHED (err u106))
(define-constant ERR-INSUFFICIENT-COLLATERAL (err u107))
(define-constant ERR-INVALID-CROP-TYPE (err u108))
(define-constant ERR-CONTRACT-NOT-ACTIVE (err u109))
(define-constant ERR-DELIVERY-OVERDUE (err u110))

;; Contract parameters
(define-constant MIN-CONTRACT-DURATION u2592000) ;; 30 days in seconds
(define-constant MAX-CONTRACT-DURATION u31536000) ;; 365 days in seconds
(define-constant MIN-QUANTITY u100) ;; 100 kg minimum
(define-constant MAX-QUANTITY u10000000) ;; 10,000 kg maximum
(define-constant COLLATERAL-RATE u10) ;; 10% collateral requirement
(define-constant PLATFORM-FEE-RATE u2) ;; 2% platform fee

;; Crop types enumeration
(define-constant CROP-WHEAT u1)
(define-constant CROP-CORN u2)
(define-constant CROP-RICE u3)
(define-constant CROP-SOYBEANS u4)
(define-constant CROP-BARLEY u5)
(define-constant CROP-COFFEE u6)
(define-constant CROP-COTTON u7)
(define-constant CROP-TOMATOES u8)

;; Contract status enumeration
(define-constant STATUS-CREATED u1)
(define-constant STATUS-MATCHED u2)
(define-constant STATUS-DELIVERED u3)
(define-constant STATUS-SETTLED u4)
(define-constant STATUS-CANCELLED u5)
(define-constant STATUS-DISPUTED u6)

;; Data Variables
(define-data-var contract-paused bool false)
(define-data-var next-contract-id uint u1)
(define-data-var total-contracts-created uint u0)
(define-data-var total-volume-traded uint u0)
(define-data-var platform-treasury uint u0)

;; Data Maps

;; Futures contracts
(define-map futures-contracts
    { contract-id: uint }
    {
        farmer: principal,
        buyer: (optional principal),
        crop-type: uint,
        quantity: uint, ;; in kg
        price-per-kg: uint, ;; in micro-STX
        delivery-date: uint, ;; timestamp
        created-at: uint,
        status: uint,
        total-value: uint,
        farmer-collateral: uint,
        buyer-collateral: uint,
        quality-grade: (string-ascii 10),
        delivery-location: (string-ascii 100),
        notes: (string-ascii 256)
    }
)

;; Crop type definitions
(define-map crop-types
    { crop-id: uint }
    {
        name: (string-ascii 32),
        active: bool,
        min-price: uint,
        max-price: uint,
        quality-standards: (string-ascii 128)
    }
)

;; User profiles for farmers and buyers
(define-map user-profiles
    { user: principal }
    {
        total-contracts: uint,
        successful-deliveries: uint,
        reputation-score: uint, ;; 0-100
        verified: bool,
        registration-date: uint
    }
)

;; Collateral deposits tracking
(define-map user-collateral
    { user: principal, contract-id: uint }
    { amount: uint, deposited-at: uint }
)

;; Market prices for different crops
(define-map market-prices
    { crop-type: uint }
    {
        current-price: uint,
        last-updated: uint,
        price-trend: int ;; positive for increasing, negative for decreasing
    }
)

;; Private Functions

;; Validate crop type
(define-private (is-valid-crop-type (crop-type uint))
    (and (>= crop-type u1) (<= crop-type u8))
)

;; Calculate required collateral
(define-private (calculate-collateral (total-value uint))
    (/ (* total-value COLLATERAL-RATE) u100)
)

;; Calculate platform fee
(define-private (calculate-platform-fee (total-value uint))
    (/ (* total-value PLATFORM-FEE-RATE) u100)
)

;; Check if contract is expired
(define-private (is-contract-expired (delivery-date uint))
    (> stacks-block-height delivery-date)
)

;; Update user reputation score
(define-private (update-reputation (user principal) (successful bool))
    (let
        (
            (profile (default-to
                { total-contracts: u0, successful-deliveries: u0, reputation-score: u50, verified: false, registration-date: stacks-block-height }
                (map-get? user-profiles { user: user })
            ))
            (total-contracts (+ (get total-contracts profile) u1))
            (successful-deliveries (if successful (+ (get successful-deliveries profile) u1) (get successful-deliveries profile)))
            (new-score (if (> total-contracts u0) (/ (* successful-deliveries u100) total-contracts) u50))
        )
        (map-set user-profiles
            { user: user }
            (merge profile {
                total-contracts: total-contracts,
                successful-deliveries: successful-deliveries,
                reputation-score: new-score
            })
        )
    )
)

;; Public Functions

;; Initialize crop types
(define-public (initialize-crop-types)
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (map-set crop-types { crop-id: CROP-WHEAT } { name: "Wheat", active: true, min-price: u100000, max-price: u500000, quality-standards: "Grade A: >78% protein" })
        (map-set crop-types { crop-id: CROP-CORN } { name: "Corn", active: true, min-price: u80000, max-price: u400000, quality-standards: "Grade A: <15% moisture" })
        (map-set crop-types { crop-id: CROP-RICE } { name: "Rice", active: true, min-price: u150000, max-price: u600000, quality-standards: "Grade A: <14% broken grains" })
        (map-set crop-types { crop-id: CROP-SOYBEANS } { name: "Soybeans", active: true, min-price: u200000, max-price: u800000, quality-standards: "Grade A: <2% foreign matter" })
        (map-set crop-types { crop-id: CROP-BARLEY } { name: "Barley", active: true, min-price: u90000, max-price: u450000, quality-standards: "Grade A: >85% germination" })
        (map-set crop-types { crop-id: CROP-COFFEE } { name: "Coffee", active: true, min-price: u500000, max-price: u2000000, quality-standards: "Grade A: SCA 80+ points" })
        (map-set crop-types { crop-id: CROP-COTTON } { name: "Cotton", active: true, min-price: u300000, max-price: u1200000, quality-standards: "Grade A: Middling 1-1/8" })
        (map-set crop-types { crop-id: CROP-TOMATOES } { name: "Tomatoes", active: true, min-price: u50000, max-price: u200000, quality-standards: "Grade A: Firm, uniform color" })
        (ok true)
    )
)

;; Create a new futures contract
(define-public (create-futures-contract
    (crop-type uint)
    (quantity uint)
    (price-per-kg uint)
    (delivery-date uint)
    (quality-grade (string-ascii 10))
    (delivery-location (string-ascii 100))
    (notes (string-ascii 256))
)
    (let
        (
            (contract-id (var-get next-contract-id))
            (total-value (* quantity price-per-kg))
            (required-collateral (calculate-collateral total-value))
            (current-time stacks-block-height)
        )
        (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (is-valid-crop-type crop-type) ERR-INVALID-CROP-TYPE)
        (asserts! (and (>= quantity MIN-QUANTITY) (<= quantity MAX-QUANTITY)) ERR-INVALID-AMOUNT)
        (asserts! (> delivery-date (+ current-time MIN-CONTRACT-DURATION)) ERR-INVALID-DATE)
        (asserts! (< delivery-date (+ current-time MAX-CONTRACT-DURATION)) ERR-INVALID-DATE)
        (asserts! (> price-per-kg u0) ERR-INVALID-AMOUNT)
        
        ;; Transfer collateral from farmer
        (try! (stx-transfer? required-collateral tx-sender (as-contract tx-sender)))
        
        ;; Create the contract
        (map-set futures-contracts
            { contract-id: contract-id }
            {
                farmer: tx-sender,
                buyer: none,
                crop-type: crop-type,
                quantity: quantity,
                price-per-kg: price-per-kg,
                delivery-date: delivery-date,
                created-at: current-time,
                status: STATUS-CREATED,
                total-value: total-value,
                farmer-collateral: required-collateral,
                buyer-collateral: u0,
                quality-grade: quality-grade,
                delivery-location: delivery-location,
                notes: notes
            }
        )
        
        ;; Record collateral deposit
        (map-set user-collateral
            { user: tx-sender, contract-id: contract-id }
            { amount: required-collateral, deposited-at: current-time }
        )
        
        ;; Update counters
        (var-set next-contract-id (+ contract-id u1))
        (var-set total-contracts-created (+ (var-get total-contracts-created) u1))
        
        ;; Initialize user profile if first contract
        (if (is-none (map-get? user-profiles { user: tx-sender }))
            (map-set user-profiles
                { user: tx-sender }
                { total-contracts: u1, successful-deliveries: u0, reputation-score: u50, verified: false, registration-date: current-time }
            )
            (update-reputation tx-sender false) ;; Just update contract count
        )
        
        (ok contract-id)
    )
)

;; Buy/match a futures contract
(define-public (purchase-futures-contract (contract-id uint))
    (let
        (
            (contract (unwrap! (map-get? futures-contracts { contract-id: contract-id }) ERR-CONTRACT-NOT-FOUND))
            (required-collateral (calculate-collateral (get total-value contract)))
            (current-time stacks-block-height)
        )
        (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status contract) STATUS-CREATED) ERR-CONTRACT-ALREADY-MATCHED)
        (asserts! (not (is-contract-expired (get delivery-date contract))) ERR-CONTRACT-EXPIRED)
        (asserts! (not (is-eq tx-sender (get farmer contract))) ERR-NOT-AUTHORIZED)
        
        ;; Transfer collateral from buyer
        (try! (stx-transfer? required-collateral tx-sender (as-contract tx-sender)))
        
        ;; Update contract with buyer information
        (map-set futures-contracts
            { contract-id: contract-id }
            (merge contract {
                buyer: (some tx-sender),
                status: STATUS-MATCHED,
                buyer-collateral: required-collateral
            })
        )
        
        ;; Record buyer's collateral deposit
        (map-set user-collateral
            { user: tx-sender, contract-id: contract-id }
            { amount: required-collateral, deposited-at: current-time }
        )
        
        ;; Update trading volume
        (var-set total-volume-traded (+ (var-get total-volume-traded) (get total-value contract)))
        
        ;; Initialize buyer profile if first contract
        (if (is-none (map-get? user-profiles { user: tx-sender }))
            (map-set user-profiles
                { user: tx-sender }
                { total-contracts: u1, successful-deliveries: u0, reputation-score: u50, verified: false, registration-date: current-time }
            )
            (update-reputation tx-sender false) ;; Just update contract count
        )
        
        (ok true)
    )
)

;; Confirm delivery (called by farmer)
(define-public (confirm-delivery (contract-id uint))
    (let
        (
            (contract (unwrap! (map-get? futures-contracts { contract-id: contract-id }) ERR-CONTRACT-NOT-FOUND))
        )
        (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq tx-sender (get farmer contract)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status contract) STATUS-MATCHED) ERR-CONTRACT-NOT-ACTIVE)
        (asserts! (not (is-contract-expired (get delivery-date contract))) ERR-DELIVERY-OVERDUE)
        
        ;; Update contract status
        (map-set futures-contracts
            { contract-id: contract-id }
            (merge contract { status: STATUS-DELIVERED })
        )
        
        (ok true)
    )
)

;; Cancel contract (only if not matched)
(define-public (cancel-contract (contract-id uint))
    (let
        (
            (contract (unwrap! (map-get? futures-contracts { contract-id: contract-id }) ERR-CONTRACT-NOT-FOUND))
            (farmer-collateral (get farmer-collateral contract))
        )
        (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq tx-sender (get farmer contract)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status contract) STATUS-CREATED) ERR-CONTRACT-ALREADY-MATCHED)
        
        ;; Return farmer's collateral
        (try! (as-contract (stx-transfer? farmer-collateral tx-sender (get farmer contract))))
        
        ;; Update contract status
        (map-set futures-contracts
            { contract-id: contract-id }
            (merge contract { status: STATUS-CANCELLED })
        )
        
        (ok true)
    )
)

;; Update market price (owner only)
(define-public (update-market-price (crop-type uint) (new-price uint) (trend int))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (asserts! (is-valid-crop-type crop-type) ERR-INVALID-CROP-TYPE)
        (asserts! (> new-price u0) ERR-INVALID-AMOUNT)
        
        (map-set market-prices
            { crop-type: crop-type }
            {
                current-price: new-price,
                last-updated: stacks-block-height,
                price-trend: trend
            }
        )
        
        (ok true)
    )
)

;; Emergency pause contract (owner only)
(define-public (toggle-contract-pause)
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (var-set contract-paused (not (var-get contract-paused)))
        (ok (var-get contract-paused))
    )
)

;; Read-only Functions

;; Get contract details
(define-read-only (get-contract (contract-id uint))
    (map-get? futures-contracts { contract-id: contract-id })
)

;; Get crop type information
(define-read-only (get-crop-type (crop-id uint))
    (map-get? crop-types { crop-id: crop-id })
)

;; Get user profile
(define-read-only (get-user-profile (user principal))
    (map-get? user-profiles { user: user })
)

;; Get market price
(define-read-only (get-market-price (crop-type uint))
    (map-get? market-prices { crop-type: crop-type })
)

;; Get user collateral for specific contract
(define-read-only (get-user-collateral (user principal) (contract-id uint))
    (map-get? user-collateral { user: user, contract-id: contract-id })
)

;; Check if contract is paused
(define-read-only (is-paused)
    (var-get contract-paused)
)

;; Get contract statistics
(define-read-only (get-contract-stats)
    {
        total-contracts: (var-get total-contracts-created),
        total-volume: (var-get total-volume-traded),
        next-id: (var-get next-contract-id),
        platform-treasury: (var-get platform-treasury)
    }
)

;; List available contracts (simplified - returns contract IDs)
(define-read-only (get-available-contracts-count)
    (var-get total-contracts-created)
)
