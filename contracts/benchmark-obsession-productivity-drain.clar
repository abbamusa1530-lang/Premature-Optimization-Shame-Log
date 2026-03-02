;; benchmark-obsession-productivity-drain
;; Measures hours spent shaving milliseconds off functions that don't matter
;; Tracks the productivity cost of micro-benchmark obsession

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-invalid-input (err u202))
(define-constant err-invalid-numbers (err u203))
(define-constant err-unauthorized (err u204))

;; Productivity thresholds (in hours per millisecond saved)
(define-constant high-drain-threshold u10)
(define-constant medium-drain-threshold u5)
(define-constant low-drain-threshold u1)

;; Data Variables
(define-data-var session-counter uint u0)
(define-data-var total-drain-hours uint u0)
(define-data-var total-time-saved-ms uint u0)
(define-data-var total-sessions uint u0)

;; Data Maps
;; Stores benchmark obsession session records
(define-map benchmark-sessions
  { session-id: uint }
  {
    developer: principal,
    start-timestamp: uint,
    end-timestamp: uint,
    function-name: (string-ascii 256),
    initial-benchmark-ms: uint,
    final-benchmark-ms: uint,
    time-saved-ms: uint,
    hours-spent: uint,
    drain-score: uint,
    drain-category: (string-ascii 32),
    worth-it: bool,
    notes: (string-ascii 512)
  }
)

;; Tracks developer productivity patterns
(define-map developer-productivity
  { developer: principal }
  {
    total-sessions: uint,
    total-drain-hours: uint,
    total-time-saved-ms: uint,
    avg-drain-score: uint,
    efficiency-rating: uint,
    worthwhile-optimizations: uint
  }
)

;; Stores session comments and reflections
(define-map session-reflections
  { session-id: uint }
  {
    reflection: (string-ascii 1024),
    lessons-learned: (string-ascii 512),
    would-do-again: bool,
    reflection-timestamp: uint
  }
)

;; Private Functions

;; Calculate productivity drain score
;; Higher score = worse productivity drain
(define-private (calculate-drain-score (hours-spent uint) (time-saved-ms uint))
  (if (> time-saved-ms u0)
    ;; Hours per millisecond saved, scaled by 100 for precision
    (/ (* hours-spent u100) time-saved-ms)
    u99999 ;; Maximum drain if no time was actually saved
  )
)

;; Categorize drain based on score
(define-private (categorize-drain (drain-score uint))
  (if (>= drain-score (* high-drain-threshold u100))
    "critical"
    (if (>= drain-score (* medium-drain-threshold u100))
      "high"
      (if (>= drain-score (* low-drain-threshold u100))
        "medium"
        "low"
      )
    )
  )
)

;; Determine if optimization was worth the time
(define-private (is-optimization-worthwhile (hours-spent uint) (time-saved-ms uint))
  (and 
    (> time-saved-ms u0)
    (< (/ (* hours-spent u100) time-saved-ms) (* low-drain-threshold u100))
  )
)

;; Update developer productivity metrics
(define-private (update-developer-productivity 
  (developer principal) 
  (drain-hours uint) 
  (time-saved-ms uint)
  (drain-score uint)
  (worthwhile bool)
)
  (let
    (
      (current-stats (default-to 
        { total-sessions: u0, total-drain-hours: u0, total-time-saved-ms: u0, 
          avg-drain-score: u0, efficiency-rating: u100, worthwhile-optimizations: u0 }
        (map-get? developer-productivity { developer: developer })
      ))
      (new-sessions (+ (get total-sessions current-stats) u1))
      (new-drain-hours (+ (get total-drain-hours current-stats) drain-hours))
      (new-time-saved (+ (get total-time-saved-ms current-stats) time-saved-ms))
      (new-worthwhile (if worthwhile
        (+ (get worthwhile-optimizations current-stats) u1)
        (get worthwhile-optimizations current-stats)
      ))
      (new-avg-score (/ (+ (* (get avg-drain-score current-stats) (get total-sessions current-stats)) drain-score) new-sessions))
      (new-efficiency (if (> new-sessions u0)
        (/ (* new-worthwhile u100) new-sessions)
        u100
      ))
    )
    (map-set developer-productivity
      { developer: developer }
      {
        total-sessions: new-sessions,
        total-drain-hours: new-drain-hours,
        total-time-saved-ms: new-time-saved,
        avg-drain-score: new-avg-score,
        efficiency-rating: new-efficiency,
        worthwhile-optimizations: new-worthwhile
      }
    )
    (ok true)
  )
)

;; Public Functions

;; Log a new benchmark obsession session
(define-public (log-benchmark-session
  (function-name (string-ascii 256))
  (initial-benchmark-ms uint)
  (final-benchmark-ms uint)
  (hours-spent uint)
  (notes (string-ascii 512))
)
  (let
    (
      (session-id (+ (var-get session-counter) u1))
      (time-saved (if (> initial-benchmark-ms final-benchmark-ms)
        (- initial-benchmark-ms final-benchmark-ms)
        u0
      ))
      (drain-score (calculate-drain-score hours-spent time-saved))
      (drain-cat (categorize-drain drain-score))
      (worthwhile (is-optimization-worthwhile hours-spent time-saved))
    )
    (asserts! (> hours-spent u0) err-invalid-numbers)
    (asserts! (> (len function-name) u0) err-invalid-input)
    (asserts! (> initial-benchmark-ms u0) err-invalid-numbers)
    
    (map-set benchmark-sessions
      { session-id: session-id }
      {
        developer: tx-sender,
        start-timestamp: (- stacks-block-height hours-spent),
        end-timestamp: stacks-block-height,
        function-name: function-name,
        initial-benchmark-ms: initial-benchmark-ms,
        final-benchmark-ms: final-benchmark-ms,
        time-saved-ms: time-saved,
        hours-spent: hours-spent,
        drain-score: drain-score,
        drain-category: drain-cat,
        worth-it: worthwhile,
        notes: notes
      }
    )
    
    ;; Update global stats
    (var-set session-counter session-id)
    (var-set total-drain-hours (+ (var-get total-drain-hours) hours-spent))
    (var-set total-time-saved-ms (+ (var-get total-time-saved-ms) time-saved))
    (var-set total-sessions (+ (var-get total-sessions) u1))
    
    ;; Update developer stats
    (unwrap-panic (update-developer-productivity tx-sender hours-spent time-saved drain-score worthwhile))
    
    (ok session-id)
  )
)

;; Add reflection to a benchmark session
(define-public (add-session-reflection
  (session-id uint)
  (reflection (string-ascii 1024))
  (lessons-learned (string-ascii 512))
  (would-do-again bool)
)
  (let
    (
      (session (unwrap! (map-get? benchmark-sessions { session-id: session-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get developer session)) err-unauthorized)
    (asserts! (> (len reflection) u0) err-invalid-input)
    
    (map-set session-reflections
      { session-id: session-id }
      {
        reflection: reflection,
        lessons-learned: lessons-learned,
        would-do-again: would-do-again,
        reflection-timestamp: stacks-block-height
      }
    )
    
    (ok true)
  )
)

;; Read-only Functions

;; Get benchmark session by ID
(define-read-only (get-session-by-id (session-id uint))
  (map-get? benchmark-sessions { session-id: session-id })
)

;; Get session reflection
(define-read-only (get-session-reflection (session-id uint))
  (map-get? session-reflections { session-id: session-id })
)

;; Get developer productivity stats
(define-read-only (get-developer-productivity-stats (developer principal))
  (map-get? developer-productivity { developer: developer })
)

;; Get total benchmark sessions logged
(define-read-only (get-total-sessions)
  (ok (var-get total-sessions))
)

;; Get total productivity drain hours
(define-read-only (get-total-drain-hours)
  (ok (var-get total-drain-hours))
)

;; Get total time saved across all sessions
(define-read-only (get-total-time-saved-ms)
  (ok (var-get total-time-saved-ms))
)

;; Calculate global ROI (return on investment)
;; Returns percentage: time saved vs hours spent
(define-read-only (get-global-roi)
  (let
    (
      (total-hours (var-get total-drain-hours))
      (total-saved (var-get total-time-saved-ms))
    )
    (if (> total-hours u0)
      ;; Convert ms to hours (3600000 ms in an hour) and calculate percentage
      (ok (/ (* total-saved u100) (* total-hours u3600000)))
      (ok u0)
    )
  )
)

;; Calculate average drain score across all sessions
(define-read-only (get-average-drain-score)
  (let
    (
      (total-sess (var-get total-sessions))
      (total-hours (var-get total-drain-hours))
      (total-saved (var-get total-time-saved-ms))
    )
    (if (and (> total-sess u0) (> total-saved u0))
      (ok (calculate-drain-score total-hours total-saved))
      (ok u0)
    )
  )
)

