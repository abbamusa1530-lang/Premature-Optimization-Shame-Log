;; real-bottleneck-vs-optimized-code-misalignment
;; Tracks instances where developers optimized the wrong parts of the codebase
;; while the actual performance bottleneck remained unaddressed

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-input (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-time (err u104))

;; Data Variables
(define-data-var optimization-counter uint u0)
(define-data-var total-wasted-hours uint u0)
(define-data-var total-misalignments uint u0)

;; Data Maps
;; Stores optimization attempt records
(define-map optimization-logs
  { optimization-id: uint }
  {
    developer: principal,
    timestamp: uint,
    optimized-component: (string-ascii 256),
    optimization-description: (string-ascii 512),
    time-spent-hours: uint,
    perceived-impact: (string-ascii 128),
    actual-bottleneck-found: bool,
    actual-bottleneck: (optional (string-ascii 256)),
    misalignment-score: uint,
    notes: (string-ascii 512)
  }
)

;; Stores bottleneck reports linked to optimizations
(define-map bottleneck-reports
  { report-id: uint }
  {
    optimization-id: uint,
    reporter: principal,
    actual-bottleneck: (string-ascii 256),
    discovery-timestamp: uint,
    actual-impact: (string-ascii 128),
    time-to-discover: uint
  }
)

;; Tracks developer statistics
(define-map developer-stats
  { developer: principal }
  {
    total-optimizations: uint,
    total-misalignments: uint,
    total-wasted-hours: uint,
    accuracy-score: uint
  }
)

;; Private Functions

;; Calculate misalignment score based on time wasted and impact difference
(define-private (calculate-misalignment (time-spent uint) (found-bottleneck bool))
  (if found-bottleneck
    (* time-spent u10) ;; High misalignment if wrong optimization
    u0 ;; No misalignment if no bottleneck found yet
  )
)

;; Update developer statistics
(define-private (update-developer-stats (developer principal) (wasted-hours uint) (is-misalignment bool))
  (let
    (
      (current-stats (default-to 
        { total-optimizations: u0, total-misalignments: u0, total-wasted-hours: u0, accuracy-score: u100 }
        (map-get? developer-stats { developer: developer })
      ))
      (new-optimizations (+ (get total-optimizations current-stats) u1))
      (new-misalignments (if is-misalignment 
        (+ (get total-misalignments current-stats) u1)
        (get total-misalignments current-stats)
      ))
      (new-wasted-hours (+ (get total-wasted-hours current-stats) wasted-hours))
      (new-accuracy (if (> new-optimizations u0)
        (/ (* (- new-optimizations new-misalignments) u100) new-optimizations)
        u100
      ))
    )
    (map-set developer-stats
      { developer: developer }
      {
        total-optimizations: new-optimizations,
        total-misalignments: new-misalignments,
        total-wasted-hours: new-wasted-hours,
        accuracy-score: new-accuracy
      }
    )
    (ok true)
  )
)

;; Public Functions

;; Log a new optimization attempt
(define-public (log-optimization
  (optimized-component (string-ascii 256))
  (optimization-description (string-ascii 512))
  (time-spent-hours uint)
  (perceived-impact (string-ascii 128))
  (notes (string-ascii 512))
)
  (let
    (
      (optimization-id (+ (var-get optimization-counter) u1))
      (timestamp stacks-block-height)
    )
    (asserts! (> time-spent-hours u0) err-invalid-time)
    (asserts! (> (len optimized-component) u0) err-invalid-input)
    
    (map-set optimization-logs
      { optimization-id: optimization-id }
      {
        developer: tx-sender,
        timestamp: timestamp,
        optimized-component: optimized-component,
        optimization-description: optimization-description,
        time-spent-hours: time-spent-hours,
        perceived-impact: perceived-impact,
        actual-bottleneck-found: false,
        actual-bottleneck: none,
        misalignment-score: u0,
        notes: notes
      }
    )
    
    (var-set optimization-counter optimization-id)
    (unwrap-panic (update-developer-stats tx-sender u0 false))
    (ok optimization-id)
  )
)

;; Report the actual bottleneck discovered after optimization
(define-public (report-actual-bottleneck
  (optimization-id uint)
  (actual-bottleneck (string-ascii 256))
  (actual-impact (string-ascii 128))
)
  (let
    (
      (optimization (unwrap! (map-get? optimization-logs { optimization-id: optimization-id }) err-not-found))
      (time-to-discover (- stacks-block-height (get timestamp optimization)))
      (is-misalignment (not (is-eq (get optimized-component optimization) actual-bottleneck)))
      (misalignment-score (if is-misalignment (calculate-misalignment (get time-spent-hours optimization) true) u0))
      (report-id (+ (var-get total-misalignments) u1))
    )
    (asserts! (> (len actual-bottleneck) u0) err-invalid-input)
    (asserts! (not (get actual-bottleneck-found optimization)) err-already-exists)
    
    ;; Update optimization log
    (map-set optimization-logs
      { optimization-id: optimization-id }
      (merge optimization {
        actual-bottleneck-found: true,
        actual-bottleneck: (some actual-bottleneck),
        misalignment-score: misalignment-score
      })
    )
    
    ;; Create bottleneck report
    (map-set bottleneck-reports
      { report-id: report-id }
      {
        optimization-id: optimization-id,
        reporter: tx-sender,
        actual-bottleneck: actual-bottleneck,
        discovery-timestamp: stacks-block-height,
        actual-impact: actual-impact,
        time-to-discover: time-to-discover
      }
    )
    
    ;; Update global stats
    (if is-misalignment
      (begin
        (var-set total-misalignments (+ (var-get total-misalignments) u1))
        (var-set total-wasted-hours (+ (var-get total-wasted-hours) (get time-spent-hours optimization)))
        (unwrap-panic (update-developer-stats (get developer optimization) (get time-spent-hours optimization) true))
      )
      (unwrap-panic (update-developer-stats (get developer optimization) u0 false))
    )
    
    (ok report-id)
  )
)

;; Read-only Functions

;; Get optimization log by ID
(define-read-only (get-optimization-by-id (optimization-id uint))
  (map-get? optimization-logs { optimization-id: optimization-id })
)

;; Get bottleneck report by ID
(define-read-only (get-bottleneck-report (report-id uint))
  (map-get? bottleneck-reports { report-id: report-id })
)

;; Get developer statistics
(define-read-only (get-developer-stats (developer principal))
  (map-get? developer-stats { developer: developer })
)

;; Get total number of optimizations logged
(define-read-only (get-total-optimizations)
  (ok (var-get optimization-counter))
)

;; Get total wasted hours across all misalignments
(define-read-only (get-total-wasted-hours)
  (ok (var-get total-wasted-hours))
)

;; Get total number of misalignments detected
(define-read-only (get-total-misalignments)
  (ok (var-get total-misalignments))
)

;; Calculate global accuracy rate
(define-read-only (get-global-accuracy-rate)
  (let
    (
      (total-opts (var-get optimization-counter))
      (total-misaligns (var-get total-misalignments))
    )
    (if (> total-opts u0)
      (ok (/ (* (- total-opts total-misaligns) u100) total-opts))
      (ok u100)
    )
  )
)

