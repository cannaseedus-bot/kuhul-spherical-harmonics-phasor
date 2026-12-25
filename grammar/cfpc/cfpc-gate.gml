graph [
  schema "gml-registry/1"
  graph_id "registry/gml-cfpc-gate"
  extension [ schema_id "kuhul.semantic.cfpc-gate/1" owner "kuhul.conversation" ]

  resolver [ scheme "kuhul" kind "node_addressable" ]
  resolver [ scheme "gml"   kind "whole_graph" ]

  # Cross-reference: chat-dag.gml declares the CFPC_GATE operator; this contract expands it.
  requires [ schema_id "kuhul.semantic.chat-dag/1" reason "gap type + cfpc_trigger field" ]

  # Request envelope — what askCfpc() sends to gemma3:17882
  contract [ name "cfpc_request"
             required "model_id" required "port" required "operation"
             required "authority" required "payload" ]

  # Payload — the bounded context slice Gemma3 receives
  contract [ name "cfpc_payload"
             required "context_summary" required "gap_hint" required "dag_summary" ]

  # Response envelope — what Gemma3 must return
  contract [ name "cfpc_response"
             required "question" required "operation_result" ]

  # ==========================================================
  # FIELDS — request
  # ==========================================================

  field [ name "model_id"         type "enum"    applies_to "cfpc_request"
          values "gemma3" ]
  field [ name "port"             type "integer" applies_to "cfpc_request"
          default 17882 ]
  field [ name "operation"        type "enum"    applies_to "cfpc_request"
          values "question.generate" ]
  field [ name "authority"        type "enum"    applies_to "cfpc_request"
          values "question_only" ]
  field [ name "max_tokens"       type "integer" applies_to "cfpc_request"
          default 128 ]
  field [ name "session_included" type "boolean" applies_to "cfpc_request"
          default false ]

  # ==========================================================
  # FIELDS — payload
  # ==========================================================

  field [ name "context_summary" type "string"  applies_to "cfpc_payload"
          note "Compressed summary of accumulated DAG claims/evidence. Never the raw messages[] array." ]
  field [ name "gap_hint"        type "string"  applies_to "cfpc_payload"
          note "Description of the least-similar DAG node — the axis along which coherence is lowest." ]
  field [ name "dag_summary"     type "object"  applies_to "cfpc_payload"
          note "node_count, evidence_count, threshold, phase — no weight vectors, no axes objects." ]

  # ==========================================================
  # FIELDS — response
  # ==========================================================

  field [ name "question"          type "string"  applies_to "cfpc_response"
          note "Exactly one clarifying question. If no question is needed, the value is null." ]
  field [ name "operation_result"  type "enum"    applies_to "cfpc_response"
          values "question.proposed" "null" ]

  # ==========================================================
  # NODE TYPES
  # ==========================================================

  node [
    id 1
    kind "RequestType"
    name "cfpc_request"
    triggers "gap.status == open"
    caller "askCfpc(urgency)"
    wave_analog "sounding pulse emitted when OP_COMPARE finds no well"
    phase "Ch'en"
    authority "question_only"
  ]

  node [
    id 2
    kind "ResponseType"
    name "cfpc_response"
    produces "proposed_question | null"
    wave_analog "reflected probe: identifies the missing attractor basin"
    phase "Pop"
    authority "question_only"
    note "Response is advisory only. It may not close a gap, modify an edge, or disclose the DAG."
  ]

  node [
    id 3
    kind "AnswerType"
    name "user_answer"
    source "human input following cfpc_response.question"
    wave_analog "user answer creates well: OP_GRAVITATE from Pop phase"
    phase "Wo"
    promotes_to "evidence"
    closes_gap true
    note "When the user responds, dagAddNode(answer, weight, 'evidence') is called. The gap.status is changed to 'resolved' by adding a 'resolves' edge from the evidence node to the gap node."
  ]

  # ==========================================================
  # CONSTRAINTS — authority boundary
  # ==========================================================

  constraint [
    name "operation_must_be_question_generate"
    predicate "field_equals"
    arity 1
    scope "request"
    note "Any cfpc_request with operation != 'question.generate' is rejected before dispatch."
    authority "declaration_only"
  ]

  constraint [
    name "response_is_single_question"
    predicate "cardinality_lte_one"
    arity 1
    scope "response"
    note "Gemma3 returns exactly one question string. Array output is a protocol violation."
    authority "declaration_only"
  ]

  constraint [
    name "no_disclosure_from_cfpc_output"
    predicate "effect_forbidden"
    arity 1
    scope "response"
    note "Gemma3 question output may not trigger discloseDag(). Disclosure authority is xcfe:closure-verified or confidence_gte_threshold — neither of which a question satisfies."
    authority "declaration_only"
  ]

  constraint [
    name "no_relation_modification_from_cfpc"
    predicate "effect_forbidden"
    arity 1
    scope "response"
    note "Gemma3 output may not add or remove DAG edges. Edges are written by dagAddNode() or the chat-dag handler, never by CFPC output."
    authority "declaration_only"
  ]

  constraint [
    name "no_node_promotion_from_cfpc"
    predicate "effect_forbidden"
    arity 1
    scope "response"
    note "Gemma3 output may not change a node's type (claim → evidence → anchor). Promotion is only via dagAddNode() with an explicit type argument."
    authority "declaration_only"
  ]

  constraint [
    name "no_full_session_history_to_model"
    predicate "field_absent"
    arity 1
    scope "payload"
    note "The raw messages[] array is never sent to port 17882. Gemma3 receives context_summary (compressed) + gap_hint + dag_summary only."
    authority "declaration_only"
  ]

  constraint [
    name "gap_remains_open_after_cfpc"
    predicate "status_unchanged_by_model"
    arity 1
    scope "gap"
    note "A gap node's status stays 'open' after the CFPC question is asked. It transitions to 'resolved' only when a human answer is received and a 'resolves' edge is added (user_answer → evidence → gap)."
    authority "declaration_only"
  ]

  constraint [
    name "urgency_does_not_expand_authority"
    predicate "urgency_param_is_delay_only"
    arity 1
    scope "request"
    note "The urgency argument to askCfpc(urgency) controls the debounce delay in ms. It does not expand what Gemma3 may return or what the response may do."
    authority "declaration_only"
  ]

  # ==========================================================
  # OPERATORS — invoke and receive
  # ==========================================================

  operator [
    name "INVOKE"
    signature "gap -> cfpc_request"
    authority "question_only"
    endpoint "http://127.0.0.1:17882/v1/chat/completions"
    note "Assembles the bounded payload: context_summary from dagSummarize(), gap_hint from leastSimilarNode(). Sends POST to gemma3. Strips all messages[] before dispatch."
  ]

  operator [
    name "RECEIVE"
    signature "cfpc_response -> question | null"
    authority "question_only"
    note "Validates that operation_result == 'question.proposed' and question is a non-empty string. Any other shape is a protocol violation — returns null, does not throw."
  ]

  operator [
    name "RESOLVE_GAP"
    signature "user_answer,gap -> resolves_edge"
    authority "evaluate_only"
    caller "dagAddNode(answer, weight, 'evidence') followed by gap edge write"
    note "Closing a gap is a human-driven action via the chat input. The 'resolves' edge is written by the chat-dag handler when it processes the follow-up node after the gap."
  ]

  # ==========================================================
  # FORBIDDEN OPERATIONS (enumerated)
  # ==========================================================

  node [
    id 90
    kind "ForbiddenOp"
    name "DisclosureFromCFPCOutput"
    note "CFPC question result may not call discloseDag() or set dag.disclosed."
  ]

  node [
    id 91
    kind "ForbiddenOp"
    name "RelationEditFromCFPCOutput"
    note "CFPC output may not write edges to dag.edges[]."
  ]

  node [
    id 92
    kind "ForbiddenOp"
    name "NodePromotionFromCFPCOutput"
    note "CFPC output may not change dag.nodes[].type."
  ]

  node [
    id 93
    kind "ForbiddenOp"
    name "SessionHistoryToModel"
    note "Full conversation messages[] are never serialized into the cfpc_payload."
  ]

  node [
    id 94
    kind "ForbiddenOp"
    name "CFPCAutoResolveGap"
    note "askCfpc() may not set gap.status = 'resolved'. Only the RESOLVE_GAP operator (human-driven) may do this."
  ]

  node [
    id 95
    kind "ForbiddenOp"
    name "CFPCGrantAuthority"
    note "A model-generated question is not an authority grant. Gemma3 output has authority='question_only' and cannot promote itself to 'session' or 'evaluate_only'."
  ]

  # ==========================================================
  # PHASE AND WAVE CORRESPONDENCE
  # ==========================================================

  note "CFPC gate fires during Ch'en phase: OP_COMPARE found no matching well, coherence is below dag.threshold (0.72)."
  note "The sounding-pulse model: Gemma3 question is a probe emitted toward the missing attractor basin. The user's answer is the reflected signal that creates the well."
  note "askCfpc() maps to Pop (detect): identify the least-similar node, assemble the probe context."
  note "The user's answer lands as evidence (Wo: bind context) which then gets crystallized to Yax if the gap closes."
  note "RESOLVE_GAP writes a 'resolves' edge — the same edge relation declared in chat-dag.gml EdgeRelation id=13."
  note "When all gaps are resolved (gap.status != 'open' for all gap nodes), evaluateDagGate() runs the standard threshold check."
  note "Gemma3 at port 17882 is the CFPC model. The daemon's default Qwen service (port 8181) handles general model calls; they share no session state."
  note "urgency=0 (immediate) fires for gap nodes; urgency > 0 is a debounce delay for threshold-based probing after claim accumulation."
]
