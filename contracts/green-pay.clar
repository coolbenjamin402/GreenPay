;; GreenPay - Green Reward Wallet
;; A simple, single-contract rewards ledger for eco-friendly actions.
;; No cross-contract calls. No traits. Clean, minimal Clarity.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Constants and error codes
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-constant CONTRACT-NAME "green-pay")
(define-constant CONTRACT-VERSION u1)

(define-constant ERR-NOT-ADMIN u100)
(define-constant ERR-ALREADY-INIT u101)
(define-constant ERR-PAUSED u102)
(define-constant ERR-NOT-VERIFIER u103)
(define-constant ERR-UNKNOWN-TYPE u104)
(define-constant ERR-TYPE-INACTIVE u105)
(define-constant ERR-UNKNOWN-ACTION u106)
(define-constant ERR-ACTION-APPROVED u107)
(define-constant ERR-INSUFFICIENT-BAL u108)
(define-constant ERR-UNKNOWN-ITEM u109)
(define-constant ERR-ITEM-INACTIVE u110)
(define-constant ERR-INVALID-INPUT u111)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data variables
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Admin is set once by the first caller of (init-admin)
(define-data-var admin (optional principal) none)

;; Emergency pause switch
(define-data-var paused bool false)

;; Auto-incrementing identifiers
(define-data-var next-type-id uint u1)
(define-data-var next-action-id uint u1)
(define-data-var next-item-id uint u1)

;; Supply of outstanding points (mints - burns)
(define-data-var total-supply uint u0)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Storage maps
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Point balances per principal
(define-map balances { owner: principal } { balance: uint })

;; Allow-listed verifiers
(define-map verifiers { who: principal } { allowed: bool })

;; Action types configured by admin
(define-map action-types { id: uint }
  { name: (string-ascii 48),
    points: uint,
    active: bool })

;; User-submitted actions
(define-map actions { id: uint }
  { user: principal,
    type-id: uint,
    note: (string-ascii 160),
    approved: bool,
    verifier: (optional principal),
    points: uint })

;; Redeemable items (badges, vouchers)
(define-map items { id: uint }
  { name: (string-ascii 48),
    cost: uint,
    active: bool,
    redeemed: uint })

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Internal helpers (private)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-private (ensure-admin)
  (match (var-get admin)
    admin-p
      (if (is-eq admin-p tx-sender) (ok true) (err ERR-NOT-ADMIN))
    (err ERR-NOT-ADMIN)))

(define-private (ensure-not-paused)
  (if (var-get paused) (err ERR-PAUSED) (ok true)))

(define-private (get-balance-internal (who principal))
  (match (map-get? balances { owner: who })
    entry (get balance entry)
    u0))

(define-private (set-balance! (who principal) (new-bal uint))
  (begin
    (map-set balances { owner: who } { balance: new-bal })
    (ok true)))

(define-private (safe-add (a uint) (b uint))
  ;; uint addition is checked by Clarity; return (ok (+ a b)) for uniformity
  (ok (+ a b)))

(define-private (safe-sub (a uint) (b uint))
  (if (>= a b)
      (ok (- a b))
      (err ERR-INSUFFICIENT-BAL)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Read-only views
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (get-contract)
  { name: CONTRACT-NAME, version: CONTRACT-VERSION })

(define-read-only (get-admin)
  (var-get admin))

(define-read-only (is-admin (who principal))
  (is-eq (var-get admin) (some who)))

(define-read-only (is-paused)
  (var-get paused))

(define-read-only (is-verifier (who principal))
  (match (map-get? verifiers { who: who }) v (get allowed v) false))

(define-read-only (get-balance (who principal))
  (get-balance-internal who))

(define-read-only (get-total-supply)
  (var-get total-supply))

(define-read-only (get-action-type (id uint))
  (map-get? action-types { id: id }))

(define-read-only (get-action (id uint))
  (map-get? actions { id: id }))

(define-read-only (get-item (id uint))
  (map-get? items { id: id }))

(define-read-only (get-counters)
  { next-type-id: (var-get next-type-id),
    next-action-id: (var-get next-action-id),
    next-item-id: (var-get next-item-id) })

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Administration
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (init-admin)
  (if (is-some (var-get admin))
      (err ERR-ALREADY-INIT)
      (begin (var-set admin (some tx-sender)) (ok true))))

(define-public (pause)
  (begin
    (try! (ensure-admin))
    (var-set paused true)
    (ok true)))

(define-public (unpause)
  (begin
    (try! (ensure-admin))
    (var-set paused false)
    (ok true)))

(define-public (add-verifier (who principal))
  (begin
    (try! (ensure-admin))
    (map-set verifiers { who: who } { allowed: true })
    (ok true)))

(define-public (remove-verifier (who principal))
  (begin
    (try! (ensure-admin))
    (map-delete verifiers { who: who })
    (ok true)))

(define-public (add-action-type (name (string-ascii 48)) (points uint))
  (begin
    (try! (ensure-admin))
    (if (is-eq points u0)
        (err ERR-INVALID-INPUT)
        (let ((id (var-get next-type-id)))
          (map-insert action-types { id: id }
            { name: name, points: points, active: true })
          (var-set next-type-id (+ id u1))
          (ok id)))))

(define-public (update-action-type (id uint) (name (string-ascii 48)) (points uint) (active bool))
  (begin
    (try! (ensure-admin))
    (match (map-get? action-types { id: id })
      at
        (begin
          (map-set action-types { id: id }
            { name: name, points: points, active: active })
          (ok true))
      (err ERR-UNKNOWN-TYPE))))

(define-public (register-item (name (string-ascii 48)) (cost uint))
  (begin
    (try! (ensure-admin))
    (if (is-eq cost u0)
        (err ERR-INVALID-INPUT)
        (let ((id (var-get next-item-id)))
          (map-insert items { id: id }
            { name: name, cost: cost, active: true, redeemed: u0 })
          (var-set next-item-id (+ id u1))
          (ok id)))))

(define-public (set-item-active (id uint) (active bool))
  (begin
    (try! (ensure-admin))
    (match (map-get? items { id: id })
      it
        (begin
          (map-set items { id: id }
            { name: (get name it),
              cost: (get cost it),
              active: active,
              redeemed: (get redeemed it) })
          (ok true))
      (err ERR-UNKNOWN-ITEM))))

(define-public (mint-to (recipient principal) (amount uint))
  (begin
    (try! (ensure-admin))
    (if (is-eq amount u0)
        (err ERR-INVALID-INPUT)
        (let ((old (get-balance-internal recipient)))
          (map-set balances { owner: recipient } { balance: (+ old amount) })
          (var-set total-supply (+ (var-get total-supply) amount))
          (ok true)))))

(define-public (burn-from (owner principal) (amount uint))
  (begin
    (try! (ensure-admin))
    (if (is-eq amount u0)
        (err ERR-INVALID-INPUT)
        (let ((old (get-balance-internal owner)))
          (match (safe-sub old amount)
            new-bal
              (begin
                (map-set balances { owner: owner } { balance: new-bal })
                (var-set total-supply (- (var-get total-supply) amount))
                (ok true))
            err-code (err err-code))))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; User flows
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (submit-action (type-id uint) (note (string-ascii 160)))
  (begin
    (try! (ensure-not-paused))
    (match (map-get? action-types { id: type-id })
      at
        (if (get active at)
            (let ((id (var-get next-action-id)))
              (map-insert actions { id: id }
                { user: tx-sender,
                  type-id: type-id,
                  note: note,
                  approved: false,
                  verifier: none,
                  points: u0 })
              (var-set next-action-id (+ id u1))
              (ok id))
            (err ERR-TYPE-INACTIVE))
      (err ERR-UNKNOWN-TYPE))))

(define-public (approve-action (action-id uint))
  (begin
    (try! (ensure-not-paused))
    (if (not (is-verifier tx-sender))
        (err ERR-NOT-VERIFIER)
        (match (map-get? actions { id: action-id })
          a
            (if (get approved a)
                (err ERR-ACTION-APPROVED)
                (match (map-get? action-types { id: (get type-id a) })
                  at
                    (if (not (get active at))
                        (err ERR-TYPE-INACTIVE)
                        (let ((pts (get points at))
                              (user (get user a)))
                          (map-set actions { id: action-id }
                            { user: user,
                              type-id: (get type-id a),
                              note: (get note a),
                              approved: true,
                              verifier: (some tx-sender),
                              points: pts })
                          (let ((old (get-balance-internal user)))
                            (map-set balances { owner: user } { balance: (+ old pts) }))
                          (var-set total-supply (+ (var-get total-supply) pts))
                          (ok pts)))
                  (err ERR-UNKNOWN-TYPE)))
          (err ERR-UNKNOWN-ACTION)))))

(define-public (redeem (item-id uint))
  (begin
    (try! (ensure-not-paused))
    (match (map-get? items { id: item-id })
      it
        (if (not (get active it))
            (err ERR-ITEM-INACTIVE)
            (let ((cost (get cost it))
                  (me tx-sender)
                  (old (get-balance-internal tx-sender)))
              (match (safe-sub old cost)
                new-bal
                  (begin
                    (map-set balances { owner: me } { balance: new-bal })
                    (map-set items { id: item-id }
                      { name: (get name it),
                        cost: cost,
                        active: true,
                        redeemed: (+ (get redeemed it) u1) })
                    (var-set total-supply (- (var-get total-supply) cost))
                    (print { event: "redeem", who: me, item-id: item-id, cost: cost })
                    (ok true))
                err-code (err err-code))))
      (err ERR-UNKNOWN-ITEM))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Convenience functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (register-defaults)
  ;; Admin-only helper to preload common action types and items.
  (begin
    (try! (ensure-admin))
    (try! (add-action-type "recycle" u5))
    (try! (add-action-type "bike-commute" u10))
    (try! (add-action-type "public-transit" u8))
    (try! (register-item "bronze-badge" u50))
    (try! (register-item "silver-badge" u100))
    (try! (register-item "gold-badge" u250))
    (ok true)))
