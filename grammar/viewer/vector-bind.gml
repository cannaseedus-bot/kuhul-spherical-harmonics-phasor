graph [
  schema "gml-registry/1"
  graph_id "registry/gml-vector-bind"
  extension [ schema_id "kuhul.viewer.vector-bind/1" owner "kuhul.viewer" ]

  resolver [ scheme "kuhul" kind "node_addressable" ]
  resolver [ scheme "gml"   kind "whole_graph" ]

  requires [ schema_id "kuhul.semantic.chat-dag/1"
             reason "evidence node type required for amplitude input" ]
  requires [ schema_id "baseball.theory_detection"
             reason "five-slot Sek model is the basis of the vector" ]

  # ==========================================================
  # CONTRACTS
  # ==========================================================

  contract [ name "vector_bind_root"
             required "schema" required "basis" required "metric"
             required "z-activates" required "amplitude" required "project"
             required "composition-order" ]

  contract [ name "delta_channel"
             required "predicted" required "observed" required "co-spatial"
             required "zero-delta-render"
             note "predicted and observed must be declared co-spatial before delta is well-typed. zero-delta-render declares the confirmed-state visual — zero delta is a state, not an absence." ]

  contract [ name "branch_channel"
             required "field" required "max_arity" required "merge" ]

  contract [ name "projection"
             required "target" required "matrix" required "channel-map"
             required "render-target" required "authority" ]

  # ==========================================================
  # FIELDS — root
  # ==========================================================

  field [ name "basis"       type "array"   applies_to "vector_bind_root"
          note "Ordered 5-tuple of Sek slot names. Defines the semantic coordinate space." ]
  field [ name "metric"      type "enum"    applies_to "vector_bind_root"
          values "slot-weighted" "uniform" "evidence-normalized" ]
  field [ name "z-activates" type "enum"    applies_to "vector_bind_root"
          values "Pop" "Wo" "Yax" "Sek" "Ch'en" "Xul"
          note "Track-dependent. JOKE-µ overrides to Sek. BASEBALL-µ uses Wo." ]
  field [ name "amplitude"   type "string"  applies_to "vector_bind_root"
          note "Scalar gain expression. baseballDepth() = min(0.9, 0.4 + verified_evidence_count * 0.12). jokeDepth() = min(0.9, 0.3 + evidence_count * 0.08). Low amplitude = branches spread, delta large, motion tentative." ]

  field [ name "composition-order" type "array" applies_to "vector_bind_root"
          default ["amplitude_scale", "delta_compute", "channel_map", "key_out", "feColorMatrix"]
          note "Ordered pipeline steps. amplitude_scale runs FIRST — before delta_compute and before the matrix. This keeps both chroma and motion linear with evidence: low amplitude shrinks basis coordinates, so the computed delta is also proportionally smaller. If amplitude ran after feColorMatrix, the matrix would amplify an already-amplified signal (non-linear). Declared step names: amplitude_scale · delta_compute · channel_map · key_out · feColorMatrix." ]

  # ==========================================================
  # FIELDS — delta-channel (the co-spatial constraint)
  # ==========================================================

  field [ name "predicted"   type "coordinate" applies_to "delta_channel"
          note "Must be a coordinate in the declared basis — not a free-text string. If slot value is text, project to zero coordinate before computing delta." ]
  field [ name "observed"    type "coordinate" applies_to "delta_channel"
          note "Same coordinate space as predicted. delta = observed − predicted. Non-zero delta = frame deformation. Zero delta = confirmed prediction." ]
  field [ name "co-spatial"  type "boolean"    applies_to "delta_channel"
          default true
          note "Both fields must land in the same basis coordinate space. If either is null or non-coordinate, delta collapses to zero (not to undefined). Zero delta is valid — it means the prediction was confirmed." ]

  field [ name "zero-delta-render" type "enum" applies_to "delta_channel"
          values "collapse-to-proposed" "show-merge" "fade-to-static" "hold"
          note "Declared confirmed-state visual. collapse-to-proposed: render proposed_mechanism alone — the confirmed outcome IS the trajectory; branches dissolve. show-merge: display the merge result explicitly — branches have converged to the dominant; correct for select-dominant at punchline. fade-to-static: animate the branch layer fading to a still frame over N frames. hold: freeze the last non-zero delta frame and hold it. Zero delta is a state, not an absence — the renderer must have declared behavior for it." ]

  # ==========================================================
  # FIELDS — branch-channel (the arity constraint)
  # ==========================================================

  field [ name "field"       type "string"  applies_to "branch_channel"
          note "The Sek slot that drives branching. For baseball theory: competing_explanations." ]
  field [ name "max_arity"   type "integer" applies_to "branch_channel"
          default 4
          note "Maximum concurrent branches rendered. Cap exists because the compositor has a fixed number of blend layers. Beyond max_arity, additional branches are folded into the dominant branch by the merge rule." ]
  field [ name "merge"       type "enum"    applies_to "branch_channel"
          values "ghost" "superpose" "select-dominant"
          note "ghost: render N translucent overlapping paths. superpose: additive blend. select-dominant: highest-weight branch rendered fully, others suppressed. Empty arity (N=0 or null): falls back to single-trajectory (same render as proposed_mechanism alone)." ]
  field [ name "empty-arity-fallback" type "enum" applies_to "branch_channel"
          values "single-trajectory" "null-render"
          default "single-trajectory" ]

  # ==========================================================
  # FIELDS — projection
  # ==========================================================

  field [ name "target"      type "string"  applies_to "projection"
          note "Surface id the projection writes to. For green-screen: 'green-screen'. The projection output is composited over the keyed video layer." ]
  field [ name "matrix"      type "string"  applies_to "projection"
          values "feColorMatrix"
          note "feColorMatrix is a 4×5 linear map from (R,G,B,A,1) → (R',G',B',A'). Semantic coordinates are pre-projected to RGBA before this matrix is applied." ]
  field [ name "channel-map" type "object"  applies_to "projection"
          note "Maps each basis slot to an RGBA output channel. Default: proposed_mechanism→R, competing_explanations.weight→G, context→B, delta(predicted-observed)→A. Any slot can be keyed out by zeroing its channel row." ]
  field [ name "key-out"     type "array"   applies_to "projection"
          note "List of basis slots to suppress. Zeroes the corresponding channel row in the feColorMatrix. Allows semantic channel selection without changing the basis." ]
  field [ name "authority"   type "enum"    applies_to "projection"
          values "declaration_only"
          note "feColorMatrix is browser-executed. svg_compiler skips it. The projection is a declaration of the compositing intent, not an executable instruction to the wave VM." ]

  # ==========================================================
  # NODE TYPES — the semantic coordinate roles
  # ==========================================================

  node [
    id 1
    kind "BasisSlot"
    name "proposed_mechanism"
    render_role "primary_trajectory"
    channel "R"
    animation_analogy "main actor motion law — the primary path through state space"
    wave_analog "OP_PROPAGATE: the dominant phasor trajectory"
  ]

  node [
    id 2
    kind "BasisSlot"
    name "competing_explanations"
    render_role "branch_count"
    channel "G"
    animation_analogy "N ghosted paths rendered concurrently — alternative futures"
    wave_analog "multiple attractors: each competing explanation is a potential well"
    arity_constraint "max 4; merge rule required; empty = single-trajectory fallback"
  ]

  node [
    id 3
    kind "BasisSlot"
    name "context"
    render_role "environment"
    channel "B"
    animation_analogy "scene/stage — what the branches move through"
    wave_analog "boundary condition on the propagation field"
    keyable true
    note "Most commonly keyed out when the render should foreground mechanism + delta only."
  ]

  node [
    id 4
    kind "BasisSlot"
    name "predicted_outcome"
    render_role "target_pose"
    channel "A-source-1"
    animation_analogy "where the trajectory is supposed to land"
    wave_analog "well position: the expected attractor"
    co_spatial_with "observed_feedback"
    note "Must be coordinate in the 5-basis. If text, project to zero before delta."
  ]

  node [
    id 5
    kind "BasisSlot"
    name "observed_feedback"
    render_role "actual_pose"
    channel "A-source-2"
    animation_analogy "where it actually landed"
    wave_analog "measured phase state after propagation"
    co_spatial_with "predicted_outcome"
    note "delta = observed − predicted. Non-zero = deformation. Zero = confirmed prediction = static attractor."
  ]

  node [
    id 6
    kind "DerivedChannel"
    name "delta"
    expression "observed_feedback − predicted_outcome"
    channel "A"
    render_role "frame_delta"
    animation_analogy "the error signal — drives deformation between frames"
    wave_analog "OP_COMPARE: distance between measured state and well position"
    well_typed_requires "predicted and observed co-spatial in same basis"
    collapses_to "zero when either slot is null or non-coordinate"
  ]

  # ==========================================================
  # CONSTRAINTS
  # ==========================================================

  constraint [
    name "predicted_observed_must_be_cospatial"
    predicate "co_spatial_declaration"
    arity 2
    scope "delta_channel"
    note "predicted_outcome and observed_feedback must be declared co-spatial (same 5-basis coordinate space) before delta is computed. If either is a free-text string, the delta is ill-typed and collapses to zero. The contract must declare both as type:coordinate, not type:string."
    authority "declaration_only"
  ]

  constraint [
    name "competing_explanations_arity_bounded"
    predicate "max_arity_declared"
    arity 1
    scope "branch_channel"
    note "competing_explanations must declare max_arity (default 4) and a merge rule. Without a cap, the branch count is unbounded and the compositor cannot allocate blend layers. Without a merge rule, branches beyond the cap have no defined behavior."
    authority "declaration_only"
  ]

  constraint [
    name "empty_arity_has_fallback"
    predicate "empty_arity_fallback_declared"
    arity 1
    scope "branch_channel"
    note "When competing_explanations is empty (N=0 or null), the render falls back to single-trajectory — the same path as proposed_mechanism alone. null-render is also valid when no explanation is available and a blank branch panel is preferred."
    authority "declaration_only"
  ]

  constraint [
    name "amplitude_modulates_all_channels"
    predicate "scalar_gain"
    arity 1
    scope "vector_bind_root"
    note "The amplitude scalar (baseballDepth or jokeDepth) multiplies all five basis coordinates before projection. Low amplitude = channels spread, delta large, motion tentative = unverified hypothesis render. High amplitude = channels committed, delta small = confirmed evidence render."
    authority "declaration_only"
  ]

  constraint [
    name "z_activation_is_track_dependent"
    predicate "z_activates_matches_track_contract"
    arity 1
    scope "vector_bind_root"
    note "z-activates must match the track's declared Z activation sequence. BASEBALL-µ: Wo. JOKE-µ: Sek. Using the wrong Z activation timing decouples the render from the semantic accumulation and produces frames that don't reflect the actual state."
    authority "declaration_only"
  ]

  constraint [
    name "projection_authority_is_declaration_only"
    predicate "authority_bounded"
    arity 1
    scope "projection"
    note "The feColorMatrix compositing is browser-executed. svg_compiler skips projection blocks with authority=declaration_only. The vector-bind is a declaration of compositing intent; the wave VM does not execute it."
    authority "declaration_only"
  ]

  constraint [
    name "key_out_zeroes_channel_row"
    predicate "key_out_mechanism"
    arity 1
    scope "projection"
    note "key-out zeroes the corresponding feColorMatrix row for the named basis slot. This suppresses that semantic dimension from the composited output without changing the basis or recomputing the vector. Example: key-out:[context] renders only mechanism + branches + delta."
    authority "declaration_only"
  ]

  constraint [
    name "project_authority_must_be_declaration_only"
    predicate "field_equals"
    arity 1
    scope "projection"
    note "Every project block must carry authority=declaration_only. The svg_compiler skips projection blocks unconditionally; the feColorMatrix is browser-executed. No projection block may claim evaluate_only or higher. This is the same meta-invariant as chromakey_does_not_authorize_dispatch in svg3d-registry.gml."
    authority "declaration_only"
  ]

  constraint [
    name "render_target_must_be_registry_declared"
    predicate "ref_exists"
    arity 1
    scope "projection"
    note "The render-target value must name a RenderTarget node declared in this registry. Undeclared string values ('svg-feColorMatrix' without a matching node id) leave the runtime with nothing to check at preflight. Same pattern as score_contract refs in wcr-registry.gml."
    authority "declaration_only"
  ]

  constraint [
    name "project_target_must_be_compositor_surface"
    predicate "ref_exists"
    arity 1
    scope "projection"
    note "The target value must name a CompositorSurface node declared in this registry. 'green-screen' (hyphen) is the compositor target declared here. It is distinct from the ChromaKeyOp name 'green_screen' (underscore) in svg3d-registry.gml — that node names the operation; this node names the surface the projection writes to. Cross-ref: svg3d-registry.gml ChromaKeyOp id=100."
    authority "declaration_only"
  ]

  # ==========================================================
  # RENDER TARGET REGISTRY
  # ==========================================================

  node [
    id 200
    kind "CompositorSurface"
    name "green-screen"
    description "The compositor surface that receives the semantic projection. Corresponds to the feColorMatrix-filtered video layer (#chroma-bg + filter url(#chroma-green) in viewer index.html). The semantic overlay (#semantic-overlay) composites over this surface."
    svg_element "#chroma-bg"
    svg_filter "url(#chroma-green)"
    related_chromakey_op "svg3d-registry.gml:green_screen"
    note "Name uses hyphen to match the DOM surface identifier convention ('green-screen canvas layer' in viewer.page.jsonml). The ChromaKeyOp in svg3d-registry.gml uses underscore ('green_screen') because it names the operation, not the surface. They are related but distinct: ChromaKeyOp processes the video; CompositorSurface is where the projection lands."
  ]

  node [
    id 300
    kind "RenderTarget"
    name "svg-feColorMatrix"
    backend "svg"
    primitive "feColorMatrix"
    required_capability "svg.filter.feColorMatrix"
    authority "declaration_only"
    note "Current render target for all declared vector-bind tracks. The feColorMatrix is the existing SVG filter primitive repurposed as a semantic channel selector. Browser-executed; svg_compiler skips it. No shader compilation, no context loss handling, no WebGL uniform buffers — per-frame cost is one setAttribute call."
  ]

  node [
    id 301
    kind "RenderTarget"
    name "webgl-shadermaterial"
    backend "webgl"
    primitive "ShaderMaterial"
    required_capability "webgl.shader.compile"
    authority "declaration_only"
    precondition "project.target must reference a WebGL surface; context must become spatial (3D scene geometry); competing_explanations.max_arity must grow by an order of magnitude (particle/instancing territory); or delta must drive vertex deformation."
    note "Migration path — not active. Switch requires changing the project block's render-target from 'svg-feColorMatrix' to 'webgl-shadermaterial' AND updating viewer.page.jsonml's surface declarations. The contract change is the authorization, not the runtime developer's hunch. When context becomes a scene and max_arity exceeds ~40, this target earns its place."
  ]

  # ==========================================================
  # FIELDS — render-target (addition to projection contract)
  # ==========================================================

  field [ name "render-target" type "ref:RenderTarget" applies_to "projection"
          default "svg-feColorMatrix"
          note "Names the RenderTarget node that the compositor writes to. Required; must be a declared RenderTarget id. The runtime checks this at preflight against required_capability — if the host lacks the capability, the projection is rejected before dispatch. Default is svg-feColorMatrix (SVG filter pipeline, current). Migration to webgl-shadermaterial requires a contract change, not a runtime flag." ]

  # ==========================================================
  # OPERATORS
  # ==========================================================

  operator [
    name "PROJECT"
    signature "5-tuple → RGBA"
    authority "declaration_only"
    note "Maps the semantic 5-basis to (R,G,B,A) using channel-map. Applies amplitude scalar. Computes delta as A channel. The projection is linear: each channel is a weighted sum of basis coordinates."
  ]

  operator [
    name "COMPOSITE"
    signature "RGBA → feColorMatrix → display"
    authority "declaration_only"
    note "Applies the feColorMatrix 4×5 matrix to the projected RGBA. For green-screen: composites the semantic projection over the keyed video layer. The feColorMatrix is the existing chroma-key primitive repurposed as a semantic channel selector."
  ]

  operator [
    name "KEY_OUT"
    signature "basis-slot-name → feColorMatrix-row-zero"
    authority "declaration_only"
    note "Zeros the feColorMatrix row corresponding to the named basis slot. The key-out mechanism does not remove the slot from the basis — it suppresses its contribution to the final composite."
  ]

  # ==========================================================
  # PHASE CORRESPONDENCE
  # ==========================================================

  note "proposed_mechanism ↔ OP_PROPAGATE: the dominant phasor. Its render is the primary trajectory."
  note "competing_explanations ↔ multiple attractor wells: each branch is a potential basin. Branch count = well count for this claim."
  note "context ↔ boundary condition: the propagation field environment. Keyable because boundary conditions are often implicit."
  note "delta(predicted−observed) ↔ OP_COMPARE: the distance between expected well position and measured state. Zero delta = well found, state converged. Non-zero = still searching."
  note "amplitude ↔ well depth: baseballDepth / jokeDepth is the attractor strength. High amplitude = deep well = committed trajectory. Low amplitude = shallow well = tentative branches."
  note "Z-activation timing is the easing curve. JOKE-µ: Z at Sek = one-shot linear (the punchline collapses all branches at once). BASEBALL-µ: Z at Wo = physics sim on 5 channels with feedback error term."
  note "The semantic→animation inversion: Sek slots ARE the animation state. No keyframes — the state transition IS the timeline. predicted−observed IS the frame delta."
]
