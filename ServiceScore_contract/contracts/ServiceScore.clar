;; title: ServiceScore
;; version: 1.0.0
;; summary: Service provider reputation oracle
;; description: Measures reliability, quality consistency, and customer feedback
;;              with service-category specific scoring weightings

;; ========================================
;; CONSTANTS
;; ========================================

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-PROVIDER-NOT-FOUND (err u101))
(define-constant ERR-CATEGORY-NOT-FOUND (err u102))
(define-constant ERR-INVALID-SCORE (err u103))
(define-constant ERR-PROVIDER-EXISTS (err u104))
(define-constant ERR-CATEGORY-EXISTS (err u105))
(define-constant ERR-INVALID-WEIGHT (err u106))
(define-constant ERR-SELF-REVIEW (err u107))
(define-constant ERR-ALREADY-REVIEWED (err u108))
(define-constant ERR-INVALID-CATEGORY (err u109))

;; Score boundaries (0-100 scale, stored as 0-10000 for precision)
(define-constant MIN-SCORE u0)
(define-constant MAX-SCORE u10000)
(define-constant PRECISION u100)

;; Weight boundaries (must sum to 100 for a category)
(define-constant MAX-WEIGHT u100)

;; ========================================
;; DATA VARIABLES
;; ========================================

;; Category counter for unique IDs
(define-data-var category-counter uint u0)

;; Total number of registered providers
(define-data-var total-providers uint u0)

;; ========================================
;; DATA MAPS
;; ========================================

;; Service category definitions with scoring weights
;; Weights: reliability-weight + quality-weight + feedback-weight = 100
(define-map service-categories
    { category-id: uint }
    {
        name: (string-ascii 50),
        reliability-weight: uint,    ;; Weight for reliability score (0-100)
        quality-weight: uint,        ;; Weight for quality consistency (0-100)
        feedback-weight: uint,       ;; Weight for customer feedback (0-100)
        active: bool
    }
)

;; Category name to ID lookup
(define-map category-name-to-id
    { name: (string-ascii 50) }
    { category-id: uint }
)

;; Service provider profiles
(define-map providers
    { provider: principal }
    {
        category-id: uint,
        registered-at: uint,
        total-services: uint,
        successful-services: uint,
        active: bool
    }
)

;; Provider scores (separate for granular updates)
(define-map provider-scores
    { provider: principal }
    {
        reliability-score: uint,      ;; Based on successful service completion
        quality-score: uint,          ;; Based on consistency of service quality
        feedback-score: uint,         ;; Based on customer reviews
        weighted-score: uint,         ;; Final weighted score based on category
        total-reviews: uint,
        last-updated: uint
    }
)

;; Individual customer reviews for a provider
(define-map customer-reviews
    { provider: principal, reviewer: principal }
    {
        reliability-rating: uint,     ;; 0-10000
        quality-rating: uint,         ;; 0-10000
        feedback-rating: uint,        ;; 0-10000
        comment-hash: (optional (buff 32)),  ;; Hash of off-chain comment
        timestamp: uint
    }
)

;; Track if a customer has reviewed a provider
(define-map has-reviewed
    { provider: principal, reviewer: principal }
    { reviewed: bool }
)

;; Oracle data feeders (authorized to update reliability metrics)
(define-map authorized-oracles
    { oracle: principal }
    { authorized: bool }
)

;; ========================================
;; AUTHORIZATION FUNCTIONS
;; ========================================

;; Check if caller is contract owner
(define-private (is-owner)
    (is-eq tx-sender CONTRACT-OWNER)
)

;; Check if caller is authorized oracle
(define-private (is-authorized-oracle)
    (default-to false (get authorized (map-get? authorized-oracles { oracle: tx-sender })))
)

;; ========================================
;; ADMIN FUNCTIONS
;; ========================================

;; Add an authorized oracle
(define-public (add-oracle (oracle principal))
    (begin
        (asserts! (is-owner) ERR-NOT-AUTHORIZED)
        (ok (map-set authorized-oracles { oracle: oracle } { authorized: true }))
    )
)

;; Remove an authorized oracle
(define-public (remove-oracle (oracle principal))
    (begin
        (asserts! (is-owner) ERR-NOT-AUTHORIZED)
        (ok (map-set authorized-oracles { oracle: oracle } { authorized: false }))
    )
)

;; Create a new service category with scoring weights
(define-public (create-category
    (name (string-ascii 50))
    (reliability-weight uint)
    (quality-weight uint)
    (feedback-weight uint))
    (let
        (
            (new-id (+ (var-get category-counter) u1))
            (weight-sum (+ reliability-weight (+ quality-weight feedback-weight)))
        )
        (asserts! (is-owner) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq weight-sum MAX-WEIGHT) ERR-INVALID-WEIGHT)
        (asserts! (is-none (map-get? category-name-to-id { name: name })) ERR-CATEGORY-EXISTS)

        (map-set service-categories
            { category-id: new-id }
            {
                name: name,
                reliability-weight: reliability-weight,
                quality-weight: quality-weight,
                feedback-weight: feedback-weight,
                active: true
            }
        )
        (map-set category-name-to-id { name: name } { category-id: new-id })
        (var-set category-counter new-id)
        (ok new-id)
    )
)

;; Update category weights
(define-public (update-category-weights
    (category-id uint)
    (reliability-weight uint)
    (quality-weight uint)
    (feedback-weight uint))
    (let
        (
            (category (unwrap! (map-get? service-categories { category-id: category-id }) ERR-CATEGORY-NOT-FOUND))
            (weight-sum (+ reliability-weight (+ quality-weight feedback-weight)))
        )
        (asserts! (is-owner) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq weight-sum MAX-WEIGHT) ERR-INVALID-WEIGHT)

        (ok (map-set service-categories
            { category-id: category-id }
            (merge category {
                reliability-weight: reliability-weight,
                quality-weight: quality-weight,
                feedback-weight: feedback-weight
            })
        ))
    )
)

;; Deactivate a category
(define-public (deactivate-category (category-id uint))
    (let
        (
            (category (unwrap! (map-get? service-categories { category-id: category-id }) ERR-CATEGORY-NOT-FOUND))
        )
        (asserts! (is-owner) ERR-NOT-AUTHORIZED)
        (ok (map-set service-categories
            { category-id: category-id }
            (merge category { active: false })
        ))
    )
)

;; ========================================
;; PROVIDER FUNCTIONS
;; ========================================

;; Register as a service provider in a category
(define-public (register-provider (category-id uint))
    (let
        (
            (category (unwrap! (map-get? service-categories { category-id: category-id }) ERR-CATEGORY-NOT-FOUND))
        )
        (asserts! (get active category) ERR-INVALID-CATEGORY)
        (asserts! (is-none (map-get? providers { provider: tx-sender })) ERR-PROVIDER-EXISTS)

        (map-set providers
            { provider: tx-sender }
            {
                category-id: category-id,
                registered-at: stacks-block-height,
                total-services: u0,
                successful-services: u0,
                active: true
            }
        )
        (map-set provider-scores
            { provider: tx-sender }
            {
                reliability-score: u5000,  ;; Start at 50%
                quality-score: u5000,
                feedback-score: u5000,
                weighted-score: u5000,
                total-reviews: u0,
                last-updated: stacks-block-height
            }
        )
        (var-set total-providers (+ (var-get total-providers) u1))
        (ok true)
    )
)

;; Deactivate provider account
(define-public (deactivate-provider)
    (let
        (
            (provider-data (unwrap! (map-get? providers { provider: tx-sender }) ERR-PROVIDER-NOT-FOUND))
        )
        (ok (map-set providers
            { provider: tx-sender }
            (merge provider-data { active: false })
        ))
    )
)

;; ========================================
;; ORACLE FUNCTIONS (Reliability Updates)
;; ========================================

;; Record service completion (called by oracle)
(define-public (record-service-completion (provider principal) (successful bool))
    (let
        (
            (provider-data (unwrap! (map-get? providers { provider: provider }) ERR-PROVIDER-NOT-FOUND))
            (scores (unwrap! (map-get? provider-scores { provider: provider }) ERR-PROVIDER-NOT-FOUND))
            (new-total (+ (get total-services provider-data) u1))
            (new-successful (if successful
                (+ (get successful-services provider-data) u1)
                (get successful-services provider-data)))
            (new-reliability (/ (* new-successful MAX-SCORE) new-total))
        )
        (asserts! (or (is-owner) (is-authorized-oracle)) ERR-NOT-AUTHORIZED)

        ;; Update provider stats
        (map-set providers
            { provider: provider }
            (merge provider-data {
                total-services: new-total,
                successful-services: new-successful
            })
        )

        ;; Update reliability score
        (map-set provider-scores
            { provider: provider }
            (merge scores {
                reliability-score: new-reliability,
                last-updated: stacks-block-height
            })
        )

        ;; Recalculate weighted score
        (recalculate-weighted-score provider)
    )
)

;; Update quality score based on oracle data
(define-public (update-quality-score (provider principal) (quality-score uint))
    (let
        (
            (scores (unwrap! (map-get? provider-scores { provider: provider }) ERR-PROVIDER-NOT-FOUND))
        )
        (asserts! (or (is-owner) (is-authorized-oracle)) ERR-NOT-AUTHORIZED)
        (asserts! (<= quality-score MAX-SCORE) ERR-INVALID-SCORE)

        (map-set provider-scores
            { provider: provider }
            (merge scores {
                quality-score: quality-score,
                last-updated: stacks-block-height
            })
        )
        (recalculate-weighted-score provider)
    )
)

;; ========================================
;; CUSTOMER REVIEW FUNCTIONS
;; ========================================

;; Submit a review for a provider
(define-public (submit-review
    (provider principal)
    (reliability-rating uint)
    (quality-rating uint)
    (feedback-rating uint)
    (comment-hash (optional (buff 32))))
    (let
        (
            (provider-data (unwrap! (map-get? providers { provider: provider }) ERR-PROVIDER-NOT-FOUND))
            (scores (unwrap! (map-get? provider-scores { provider: provider }) ERR-PROVIDER-NOT-FOUND))
            (existing-review (map-get? has-reviewed { provider: provider, reviewer: tx-sender }))
        )
        ;; Validations
        (asserts! (not (is-eq tx-sender provider)) ERR-SELF-REVIEW)
        (asserts! (is-none existing-review) ERR-ALREADY-REVIEWED)
        (asserts! (<= reliability-rating MAX-SCORE) ERR-INVALID-SCORE)
        (asserts! (<= quality-rating MAX-SCORE) ERR-INVALID-SCORE)
        (asserts! (<= feedback-rating MAX-SCORE) ERR-INVALID-SCORE)

        ;; Store the review
        (map-set customer-reviews
            { provider: provider, reviewer: tx-sender }
            {
                reliability-rating: reliability-rating,
                quality-rating: quality-rating,
                feedback-rating: feedback-rating,
                comment-hash: comment-hash,
                timestamp: stacks-block-height
            }
        )
        (map-set has-reviewed
            { provider: provider, reviewer: tx-sender }
            { reviewed: true }
        )

        ;; Update feedback score (weighted average with new review)
        (let
            (
                (current-reviews (get total-reviews scores))
                (new-total-reviews (+ current-reviews u1))
                (current-feedback (get feedback-score scores))
                ;; Calculate new average: ((old_avg * old_count) + new_value) / new_count
                (new-feedback-score (/ (+ (* current-feedback current-reviews) feedback-rating) new-total-reviews))
            )
            (map-set provider-scores
                { provider: provider }
                (merge scores {
                    feedback-score: new-feedback-score,
                    total-reviews: new-total-reviews,
                    last-updated: stacks-block-height
                })
            )
        )
        (recalculate-weighted-score provider)
    )
)

;; ========================================
;; SCORE CALCULATION FUNCTIONS
;; ========================================

;; Recalculate weighted score based on category weights
(define-private (recalculate-weighted-score (provider principal))
    (let
        (
            (provider-data (unwrap! (map-get? providers { provider: provider }) ERR-PROVIDER-NOT-FOUND))
            (scores (unwrap! (map-get? provider-scores { provider: provider }) ERR-PROVIDER-NOT-FOUND))
            (category (unwrap! (map-get? service-categories { category-id: (get category-id provider-data) }) ERR-CATEGORY-NOT-FOUND))
            (reliability-component (/ (* (get reliability-score scores) (get reliability-weight category)) MAX-WEIGHT))
            (quality-component (/ (* (get quality-score scores) (get quality-weight category)) MAX-WEIGHT))
            (feedback-component (/ (* (get feedback-score scores) (get feedback-weight category)) MAX-WEIGHT))
            (new-weighted-score (+ reliability-component (+ quality-component feedback-component)))
        )
        (ok (map-set provider-scores
            { provider: provider }
            (merge scores {
                weighted-score: new-weighted-score,
                last-updated: stacks-block-height
            })
        ))
    )
)

;; ========================================
;; READ-ONLY FUNCTIONS
;; ========================================

;; Get service category details
(define-read-only (get-category (category-id uint))
    (map-get? service-categories { category-id: category-id })
)

;; Get category ID by name
(define-read-only (get-category-id-by-name (name (string-ascii 50)))
    (map-get? category-name-to-id { name: name })
)

;; Get provider profile
(define-read-only (get-provider (provider principal))
    (map-get? providers { provider: provider })
)

;; Get provider scores
(define-read-only (get-provider-scores (provider principal))
    (map-get? provider-scores { provider: provider })
)

;; Get weighted score only (most commonly used)
(define-read-only (get-weighted-score (provider principal))
    (match (map-get? provider-scores { provider: provider })
        scores (some (get weighted-score scores))
        none
    )
)

;; Get human-readable score (0-100 scale)
(define-read-only (get-score-percentage (provider principal))
    (match (map-get? provider-scores { provider: provider })
        scores (some (/ (get weighted-score scores) PRECISION))
        none
    )
)

;; Get customer review for a provider
(define-read-only (get-review (provider principal) (reviewer principal))
    (map-get? customer-reviews { provider: provider, reviewer: reviewer })
)

;; Check if customer has reviewed a provider
(define-read-only (has-customer-reviewed (provider principal) (reviewer principal))
    (is-some (map-get? has-reviewed { provider: provider, reviewer: reviewer }))
)

;; Get total number of categories
(define-read-only (get-total-categories)
    (var-get category-counter)
)

;; Get total number of providers
(define-read-only (get-total-providers)
    (var-get total-providers)
)

;; Check if principal is authorized oracle
(define-read-only (is-oracle (oracle principal))
    (default-to false (get authorized (map-get? authorized-oracles { oracle: oracle })))
)

;; Get full provider reputation report
(define-read-only (get-provider-reputation-report (provider principal))
    (let
        (
            (provider-data (map-get? providers { provider: provider }))
            (scores (map-get? provider-scores { provider: provider }))
        )
        (match provider-data
            p-data (match scores
                s-data (some {
                    provider: provider,
                    category-id: (get category-id p-data),
                    registered-at: (get registered-at p-data),
                    total-services: (get total-services p-data),
                    successful-services: (get successful-services p-data),
                    active: (get active p-data),
                    reliability-score: (get reliability-score s-data),
                    quality-score: (get quality-score s-data),
                    feedback-score: (get feedback-score s-data),
                    weighted-score: (get weighted-score s-data),
                    score-percentage: (/ (get weighted-score s-data) PRECISION),
                    total-reviews: (get total-reviews s-data),
                    last-updated: (get last-updated s-data)
                })
                none
            )
            none
        )
    )
)
