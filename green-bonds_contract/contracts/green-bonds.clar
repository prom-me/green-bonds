;; title: green-bonds
;; version: 1.0.0
;; summary: Carbon-backed bond issuance and trading platform
;; description: A smart contract facilitating the issuance, trading, and management of
;;              carbon-backed bonds for sustainable finance instruments

;; traits
;;

;; token definitions
;;

;; constants
;;
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-insufficient-balance (err u104))
(define-constant err-bond-expired (err u105))
(define-constant err-bond-not-mature (err u106))
(define-constant err-bond-already-redeemed (err u107))
(define-constant err-invalid-params (err u108))
(define-constant err-bond-not-active (err u109))

;; data vars
;;
(define-data-var bond-nonce uint u0)
(define-data-var min-bond-amount uint u1000000) ;; 1 STX minimum
(define-data-var platform-fee-percent uint u2) ;; 2% platform fee

;; data maps
;;
;; Bond structure
(define-map bonds
    { bond-id: uint }
    {
        issuer: principal,
        face-value: uint,
        carbon-credits: uint, ;; Amount of carbon credits backing this bond
        issue-date: uint,
        maturity-date: uint,
        interest-rate: uint, ;; Basis points (e.g., 500 = 5%)
        is-active: bool,
        is-redeemed: bool,
        holder: principal
    }
)

;; Carbon credit registry
(define-map carbon-credits
    { owner: principal }
    { balance: uint }
)

;; Bond ownership balances
(define-map bond-balances
    { owner: principal, bond-id: uint }
    { amount: uint }
)

;; Trading offers
(define-map bond-offers
    { bond-id: uint, seller: principal }
    {
        price: uint,
        is-active: bool
    }
)

;; Platform statistics
(define-map platform-stats
    { metric: (string-ascii 20) }
    { value: uint }
)

;; public functions
;;

;; Issue a new carbon-backed bond
(define-public (issue-bond (face-value uint) (carbon-credit-amount uint) (maturity-blocks uint) (interest-rate uint))
    (let
        (
            (bond-id (+ (var-get bond-nonce) u1))
            (current-block stacks-block-height)
            (maturity-date (+ current-block maturity-blocks))
        )
        ;; Validate parameters
        (asserts! (>= face-value (var-get min-bond-amount)) err-invalid-params)
        (asserts! (> carbon-credit-amount u0) err-invalid-params)
        (asserts! (> maturity-blocks u0) err-invalid-params)
        (asserts! (<= interest-rate u10000) err-invalid-params) ;; Max 100%

        ;; Check issuer has sufficient carbon credits
        (asserts! (>= (get-carbon-balance tx-sender) carbon-credit-amount) err-insufficient-balance)

        ;; Deduct carbon credits from issuer
        (try! (deduct-carbon-credits tx-sender carbon-credit-amount))

        ;; Create bond
        (map-set bonds
            { bond-id: bond-id }
            {
                issuer: tx-sender,
                face-value: face-value,
                carbon-credits: carbon-credit-amount,
                issue-date: current-block,
                maturity-date: maturity-date,
                interest-rate: interest-rate,
                is-active: true,
                is-redeemed: false,
                holder: tx-sender
            }
        )

        ;; Set initial ownership
        (map-set bond-balances
            { owner: tx-sender, bond-id: bond-id }
            { amount: face-value }
        )

        ;; Update nonce
        (var-set bond-nonce bond-id)

        ;; Update platform stats
        (unwrap-panic (increment-stat "total-bonds-issued"))

        (ok bond-id)
    )
)

;; List bond for sale
(define-public (list-bond-for-sale (bond-id uint) (price uint))
    (let
        (
            (bond (unwrap! (map-get? bonds { bond-id: bond-id }) err-not-found))
        )
        ;; Verify caller is the holder
        (asserts! (is-eq tx-sender (get holder bond)) err-unauthorized)
        ;; Verify bond is active and not redeemed
        (asserts! (get is-active bond) err-bond-not-active)
        (asserts! (not (get is-redeemed bond)) err-bond-already-redeemed)
        ;; Verify valid price
        (asserts! (> price u0) err-invalid-amount)

        ;; Create offer
        (map-set bond-offers
            { bond-id: bond-id, seller: tx-sender }
            {
                price: price,
                is-active: true
            }
        )

        (ok true)
    )
)

;; Purchase a bond from the market
(define-public (purchase-bond (bond-id uint) (seller principal))
    (let
        (
            (bond (unwrap! (map-get? bonds { bond-id: bond-id }) err-not-found))
            (offer (unwrap! (map-get? bond-offers { bond-id: bond-id, seller: seller }) err-not-found))
            (price (get price offer))
            (platform-fee (/ (* price (var-get platform-fee-percent)) u100))
            (seller-payment (- price platform-fee))
        )
        ;; Verify offer is active
        (asserts! (get is-active offer) err-not-found)
        ;; Verify bond is active
        (asserts! (get is-active bond) err-bond-not-active)
        ;; Verify seller is current holder
        (asserts! (is-eq seller (get holder bond)) err-unauthorized)

        ;; Transfer STX from buyer to seller
        (try! (stx-transfer? seller-payment tx-sender seller))
        ;; Transfer platform fee to contract owner
        (try! (stx-transfer? platform-fee tx-sender contract-owner))

        ;; Update bond holder
        (map-set bonds
            { bond-id: bond-id }
            (merge bond { holder: tx-sender })
        )

        ;; Deactivate offer
        (map-set bond-offers
            { bond-id: bond-id, seller: seller }
            (merge offer { is-active: false })
        )

        ;; Update platform stats
        (unwrap-panic (increment-stat "total-trades"))

        (ok true)
    )
)

;; Cancel bond listing
(define-public (cancel-listing (bond-id uint))
    (let
        (
            (offer (unwrap! (map-get? bond-offers { bond-id: bond-id, seller: tx-sender }) err-not-found))
        )
        ;; Deactivate offer
        (map-set bond-offers
            { bond-id: bond-id, seller: tx-sender }
            (merge offer { is-active: false })
        )

        (ok true)
    )
)

;; Redeem matured bond
(define-public (redeem-bond (bond-id uint))
    (let
        (
            (bond (unwrap! (map-get? bonds { bond-id: bond-id }) err-not-found))
            (face-value (get face-value bond))
            (interest-payment (calculate-interest face-value (get interest-rate bond)))
            (total-payout (+ face-value interest-payment))
        )
        ;; Verify caller is the holder
        (asserts! (is-eq tx-sender (get holder bond)) err-unauthorized)
        ;; Verify bond is not already redeemed
        (asserts! (not (get is-redeemed bond)) err-bond-already-redeemed)
        ;; Verify bond has matured
        (asserts! (>= stacks-block-height (get maturity-date bond)) err-bond-not-mature)

        ;; Transfer payout from issuer to holder
        (try! (as-contract (stx-transfer? total-payout tx-sender (get holder bond))))

        ;; Return carbon credits to issuer
        (unwrap-panic (add-carbon-credits (get issuer bond) (get carbon-credits bond)))

        ;; Mark bond as redeemed
        (map-set bonds
            { bond-id: bond-id }
            (merge bond { is-redeemed: true, is-active: false })
        )

        ;; Update platform stats
        (unwrap-panic (increment-stat "total-bonds-redeemed"))

        (ok total-payout)
    )
)

;; Add carbon credits (only contract owner or authorized entities)
(define-public (add-carbon-credits-to-account (account principal) (amount uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (add-carbon-credits account amount)
    )
)

;; Update platform fee (owner only)
(define-public (set-platform-fee (new-fee uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (<= new-fee u10) err-invalid-params) ;; Max 10%
        (var-set platform-fee-percent new-fee)
        (ok true)
    )
)

;; Update minimum bond amount (owner only)
(define-public (set-min-bond-amount (new-min uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (var-set min-bond-amount new-min)
        (ok true)
    )
)

;; read only functions
;;

;; Get bond details
(define-read-only (get-bond (bond-id uint))
    (map-get? bonds { bond-id: bond-id })
)

;; Get carbon credit balance
(define-read-only (get-carbon-balance (account principal))
    (default-to u0
        (get balance (map-get? carbon-credits { owner: account }))
    )
)

;; Get bond offer
(define-read-only (get-bond-offer (bond-id uint) (seller principal))
    (map-get? bond-offers { bond-id: bond-id, seller: seller })
)

;; Get platform statistics
(define-read-only (get-platform-stat (metric (string-ascii 20)))
    (default-to u0
        (get value (map-get? platform-stats { metric: metric }))
    )
)

;; Calculate interest for a bond
(define-read-only (calculate-interest (principal-amount uint) (rate-basis-points uint))
    (/ (* principal-amount rate-basis-points) u10000)
)

;; Get current bond nonce
(define-read-only (get-bond-nonce)
    (var-get bond-nonce)
)

;; Get minimum bond amount
(define-read-only (get-min-bond-amount)
    (var-get min-bond-amount)
)

;; Get platform fee percentage
(define-read-only (get-platform-fee)
    (var-get platform-fee-percent)
)

;; Check if bond is matured
(define-read-only (is-bond-matured (bond-id uint))
    (match (map-get? bonds { bond-id: bond-id })
        bond (>= stacks-block-height (get maturity-date bond))
        false
    )
)

;; private functions
;;

;; Add carbon credits to an account
(define-private (add-carbon-credits (account principal) (amount uint))
    (let
        (
            (current-balance (get-carbon-balance account))
            (new-balance (+ current-balance amount))
        )
        (map-set carbon-credits
            { owner: account }
            { balance: new-balance }
        )
        (ok new-balance)
    )
)

;; Deduct carbon credits from an account
(define-private (deduct-carbon-credits (account principal) (amount uint))
    (let
        (
            (current-balance (get-carbon-balance account))
        )
        (asserts! (>= current-balance amount) err-insufficient-balance)
        (map-set carbon-credits
            { owner: account }
            { balance: (- current-balance amount) }
        )
        (ok true)
    )
)

;; Increment a platform statistic
(define-private (increment-stat (metric (string-ascii 20)))
    (let
        (
            (current-value (get-platform-stat metric))
            (new-value (+ current-value u1))
        )
        (map-set platform-stats
            { metric: metric }
            { value: new-value }
        )
        (ok new-value)
    )
)
