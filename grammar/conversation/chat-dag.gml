graph [
  schema "gml-registry/1"
  graph_id "registry/gml-chat-dag"
  extension [ schema_id "kuhul.semantic.chat-dag/1" owner "kuhul.conversation" ]

  resolver [ scheme "kuhul" kind "node_addressable" ]
  resolver [ scheme "gml"   kind "whole_graph" ]

  # Root DAG contract — every chat-dag node must carry id, revision, phase.
  contract [ name "chat_dag_root" required "id" required "revision" required "phase" ]

  # Node contract — type and status are required; content is the value string.
  contract [ name "chat_dag_node" required "id" required "type" required "status" ]

  # Edge contract — typed relation, not just a weight scalar.
  contract [ name "chat_dag_edge" required "from" required "to" required "relation" ]

  # Gap contract — open gap triggers CFPC gate immediately.
  contract [ name "chat_dag_gap" required "id" required "target" required "status" ]

  # ==========================================================
  # FIELDS
  # ==========================================================

  field [ name "type"      type "enum"    applies_to "chat_dag_node"
          values "claim" "evidence" "anchor" ]
  field [ name "status"    type "enum"    applies_to "chat_dag_node"
          values "unverified" "observed" "disclosed" ]
  field [ name "weight"    type "number"  applies_to "chat_dag_node" ]
  field [ name "axes"      type "object"  applies_to "chat_dag_node" ]

  field [ name "relation"  type "enum"    applies_to "chat_dag_edge"
          values "supports" "contradicts" "implies" "resolves" ]
  field [ name "weight"    type "number"  applies_to "chat_dag_edge" ]

  field [ name "status"    type "enum"    applies_to "chat_dag_gap"
          values "open" "resolved" ]

  field [ name "phase"     type "string"  applies_to "chat_dag_root" ]
  field [ name "revision"  type "integer" applies_to "chat_dag_root" ]
  field [ name "authority" type "enum"    applies_to "chat_dag_root"
          values "session" "evaluate_only" ]

  # ==========================================================
  # NODE TYPES — grounded in gyroscope field semantics
  # Lifecycle: unverified (live) → observed (attractor) → disclosed (anchor)
  # Maps to:   free phasor     → captured well state  → fixed reference frame
  # ==========================================================

  node [
    id 1
    kind "NodeType"
    name "claim"
    lifecycle_state "live"
    default_status "unverified"
    wave_analog "phasor precessing at band-l rate; not yet converged to a well"
    op_analog "OP_PROPAGATE"
    authority "evaluate_only"
  ]

  node [
    id 2
    kind "NodeType"
    name "evidence"
    lifecycle_state "attractor_candidate"
    default_status "observed"
    wave_analog "node after OP_GRAVITATE: captured phase state, pulls adjacent claims"
    op_analog "OP_GRAVITATE"
    authority "evaluate_only"
  ]

  node [
    id 3
    kind "NodeType"
    name "anchor"
    lifecycle_state "anchored"
    default_status "disclosed"
    wave_analog "node after OP_ANCHOR: fixed reference frame, bypasses propagation"
    op_analog "OP_ANCHOR"
    authority "xcfe:closure-verified"
  ]

  node [
    id 4
    kind "GapType"
    name "gap"
    lifecycle_state "open"
    wave_analog "OP_COMPARE with no matching well: coherence below threshold"
    op_analog "OP_COMPARE (no well found)"
    cfpc_trigger "immediate"
    authority "evaluate_only"
  ]

  # ==========================================================
  # EDGE RELATION TYPES
  # ==========================================================

  node [
    id 10
    kind "EdgeRelation"
    name "supports"
    weight_sign "positive"
    wave_analog "constructive coupling between adjacent nodes"
  ]

  node [
    id 11
    kind "EdgeRelation"
    name "contradicts"
    weight_sign "negative"
    wave_analog "destructive coupling; Sek phase analog: opposes/collapses"
  ]

  node [
    id 12
    kind "EdgeRelation"
    name "implies"
    weight_sign "conditional"
    wave_analog "Ch'en conditional: holds only if closure-verified"
  ]

  node [
    id 13
    kind "EdgeRelation"
    name "resolves"
    weight_sign "positive"
    wave_analog "CFPC answer collapses a gap: well found, coherence restored"
    source_type "gap"
    target_type "claim"
  ]

  # ==========================================================
  # CONSTRAINTS
  # ==========================================================

  constraint [
    name "claim_requires_content"
    predicate "field_not_empty"
    arity 1
    scope "node"
    authority "declaration_only"
  ]

  constraint [
    name "anchor_requires_xcfe_gate"
    predicate "authority_equals"
    arity 2
    scope "node"
    note "Only Ch'en-verified claims may become anchors. OP_ANCHOR analog."
    authority "declaration_only"
  ]

  constraint [
    name "gap_triggers_cfpc_immediately"
    predicate "gap_status_open"
    arity 1
    scope "node"
    note "A gap node with status=open fires askCfpc(0) without waiting for threshold."
    authority "declaration_only"
  ]

  constraint [
    name "edge_relation_is_typed"
    predicate "field_in_enum"
    arity 2
    scope "edge"
    note "Flat weight scalars are not sufficient. Every edge must carry a typed relation."
    authority "declaration_only"
  ]

  constraint [
    name "disclose_requires_anchor_or_threshold"
    predicate "disclose_gate"
    arity 2
    scope "graph"
    note "Disclosure fires when: (a) confidence >= dag.threshold (0.72), OR (b) an anchor node is present. A numerical threshold alone does not authorize disclosure — evidence provenance and unresolved dependencies must also pass."
    authority "declaration_only"
  ]

  constraint [
    name "cfpc_authority_is_question_only"
    predicate "authority_bounded"
    arity 1
    scope "operator"
    note "Gemma3 (port 17882) may only formulate questions. It may not grant disclosure authority, resolve contradictions, or modify edge relations."
    authority "declaration_only"
  ]

  constraint [
    name "kuhul_response_authority_admitted"
    predicate "authority_in_set"
    arity 2
    scope "node"
    note "kuhul-response root attrs.authority must be 'session' or 'evaluate_only'. Any other value is rejected before dispatching children."
    authority "declaration_only"
  ]

  # ==========================================================
  # OPERATORS
  # ==========================================================

  operator [
    name "ACCUMULATE"
    signature "claim|evidence,axes -> chat_dag"
    authority "declaration_only"
    note "Adds a typed node to the DAG. Automatically appends a 'supports' edge from the previous node. Resets disclosed=false if dag was already closed."
  ]

  operator [
    name "CFPC_GATE"
    signature "gap -> proposed_question | null"
    authority "question_only"
    model "gemma3"
    port 17882
    note "Bounded inference request. Gemma3 receives: accumulated summary + gap hint (least-similar node by cosine). Returns one clarifying question. Does not receive full session history."
  ]

  operator [
    name "DISCLOSE"
    signature "chat_dag -> surface"
    authority "xcfe:closure-verified OR confidence_gte_threshold"
    note "Renders findings to #surface, calls showPhase(dag.phase), records dag:disclose to session. Equivalent to OP_MEMORY: registers the attractor signature."
  ]

  operator [
    name "ANCHOR"
    signature "claim|evidence -> anchor"
    authority "xcfe:closure-verified"
    note "Promotes a node to anchor status. Anchored nodes bypass further CFPC questioning — they are admitted ground states. Equivalent to OP_ANCHOR."
  ]

  # ==========================================================
  # PHASE CORRESPONDENCE
  # ==========================================================

  note "NodeType.claim ↔ OP_PROPAGATE: precessing phasor, not yet converged to a well."
  note "NodeType.evidence ↔ OP_GRAVITATE: captured attractor state, exerts pull on adjacent claims."
  note "NodeType.anchor ↔ OP_ANCHOR: bypasses propagation, fixed reference frame. Requires xcfe:closure-verified — the Ch'en gate."
  note "GapType.gap ↔ OP_COMPARE with no well found: coherence below dag.threshold. Triggers CFPC_GATE with bounded authority (question_only)."
  note "DISCLOSE ↔ OP_MEMORY: registers the attractor signature. Convergence condition: confidence >= 0.72 OR anchor node present."
  note "The 6-fold Kuhul phase cycle (Pop/Wo/Yax/Sek/Ch'en/Xul) is the C6 resonance frame for degree-2 SH (5 modes, 6-fold symmetry). Phase rates l×π/9 lock the 9-band system to discrete stable orbits matching the phase cycle."
  note "dag.threshold = 0.72 corresponds to well.depth in the gyroscope field: the fraction of the trajectory that must be within the well before the state is considered converged."
  note "The XVM fiber loop (inject → propagate → compare → route → memory) maps to the conversation cycle Pop → Wo/Yax/Sek → Ch'en → Xul."
  note "Multiple wells (MAX_WELLS=16) correspond to concurrent semantic attractor basins. The viewer's well chips (#well-strip) are the visual projection of this multi-well state."
]
