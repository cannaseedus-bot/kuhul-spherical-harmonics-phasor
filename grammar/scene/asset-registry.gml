graph [
  schema "gml-registry/1"
  graph_id "registry/gml-asset-registry"
  extension [ schema_id "kuhul.scene.asset-registry/1" owner "kuhul.scene" ]

  resolver [ scheme "kuhul" kind "node_addressable" ]
  resolver [ scheme "gml"   kind "whole_graph" ]

  requires [ schema_id "kuhul.scene.visual-grammar/1"
             reason "template_record format and procedural_template contract are declared there" ]

  # Pipeline position:
  # visual-grammar.gml (lookup_template) → ASSET REGISTRY (this contract) → template_record
  #
  # This registry stores:
  #   1. Procedural templates — SVG element specs for known entity subclasses
  #   2. Fulfilled assets — asset_ref → entity_id bindings created after generation
  #   3. Version history — template versions; scene declarations pin to a specific version
  #
  # First vertical slice templates declared here:
  #   template:robot-silhouette-v1       — character.robot
  #   template:crystal-glow-v1           — object.artifact (glowing_crystal subtype)
  #   template:laboratory-bg-v1          — environment.laboratory
  #   template:gap-placeholder-v1        — gap entity placeholder (all subclasses)
  #
  # Every element in a template uses local coordinates with anchor at (0,0).
  # For characters: anchor = center-bottom of feet. Scale 1.0 = 120px tall.
  # For objects: anchor = center of object. Scale 1.0 = 60px tall.
  # For environments: anchor = top-left corner of scene canvas. Scale 1.0 = 640×360.

  # ==========================================================
  # CONTRACTS
  # ==========================================================

  contract [ name "template_record"
             required "id" required "entity_subclass" required "version"
             required "elements" required "bbox" required "parameterizable" ]

  contract [ name "asset_record"
             required "asset_ref" required "entity_id" required "template_ref"
             required "appearance_state" required "scene_id" ]

  contract [ name "asset_binding"
             required "entity_id" required "asset_ref" required "locked" ]

  # ==========================================================
  # FIELDS
  # ==========================================================

  field [ name "id"             type "string"  applies_to "template_record"
          note "Stable template id: 'template:robot-silhouette-v1'. Never reused for different templates." ]
  field [ name "entity_subclass" type "string"  applies_to "template_record"
          note "The entity subclass this template serves. Exact match required: 'character.robot', not 'character'." ]
  field [ name "version"        type "string"  applies_to "template_record"
          note "Template version string: 'v1'. When a template is updated, the new version gets a new id ('template:robot-silhouette-v2'). Existing scene declarations that pin to v1 are unaffected." ]
  field [ name "elements"       type "array"   applies_to "template_record"
          note "Ordered SVG element declarations. Each element: { kind, id_suffix, attributes, style }. Rendered in order: first element is drawn first (bottom of z-stack within the entity group)." ]
  field [ name "bbox"           type "object"  applies_to "template_record"
          note "{ x, y, width, height } in local coordinates at scale=1.0. Anchor at (0,0)." ]
  field [ name "parameterizable" type "array"  applies_to "template_record"
          note "List of instance-overridable property paths: ['fill_color', 'scale', 'opacity']. Dot notation for nested: 'elements.#chest-light.fill'." ]
  field [ name "appearance_states" type "array" applies_to "template_record" ]
  field [ name "state_overrides" type "object" applies_to "template_record"
          note "{ state_name: { '#element-id': { attribute: value } } }. Applied over base elements when appearance_state changes." ]
  field [ name "defs"           type "array"   applies_to "template_record"
          note "SVG <defs> entries required by this template: filters, gradients, clipPaths. Each def has an id scoped with the entity_id suffix to prevent collisions." ]
  field [ name "note"           type "string"  applies_to "template_record" ]

  field [ name "asset_ref"      type "string"  applies_to "asset_record"
          note "Stable visual asset identifier. For procedural: 'asset:robot_001:default:proc:v1'. For model_request: 'asset:robot_001:default:model:gen-20261219'. Never reused." ]
  field [ name "entity_id"      type "string"  applies_to "asset_record" ]
  field [ name "template_ref"   type "string"  applies_to "asset_record" ]
  field [ name "appearance_state" type "string" applies_to "asset_record" ]
  field [ name "scene_id"       type "string"  applies_to "asset_record" ]
  field [ name "generation_mode" type "enum"   applies_to "asset_record"
          values "procedural" "model_request" ]

  field [ name "entity_id"      type "string"  applies_to "asset_binding" ]
  field [ name "asset_ref"      type "string"  applies_to "asset_binding"
          note "The asset_ref locked to this entity_id + appearance_state combination." ]
  field [ name "locked"         type "boolean" applies_to "asset_binding"
          default false
          note "When true: this binding is immutable. No new generation may replace asset_ref for this entity_id + appearance_state within this scene. locked=true is set after the first successful generation when persistent_identity=true." ]

  # ==========================================================
  # TEMPLATE NODE 1: character.robot — template:robot-silhouette-v1
  # ==========================================================

  node [
    id 100
    kind "TemplateRecord"
    id_value "template:robot-silhouette-v1"
    entity_subclass "character.robot"
    version "v1"
    bbox_x -30  bbox_y -120  bbox_width 60  bbox_height 120
    parameterizable [ "fill_color" "scale" "opacity" "eye_color" ]
    appearance_states [ "default" "activated" "damaged" ]
    note "Geometric humanoid robot. 120px tall at scale=1.0. Anchor at center-bottom (feet). Coordinates: Y increases downward in SVG space; entity origin (0,0) is at feet, so all Y coords are negative."

    # ROOT GROUP — rendered as: <g id="{entity_id}" class="entity character robot" transform="translate(cx,cy) scale(s)">
    element_0_kind "g"
    element_0_id_suffix ""
    element_0_class "entity character robot"

    # HEAD — circle centered 100px above anchor
    element_1_kind "circle"
    element_1_id_suffix "head"
    element_1_cx 0  element_1_cy -100  element_1_r 18
    element_1_fill "#8a8a9a"  element_1_stroke "#333344"  element_1_stroke_width 2

    # LEFT EYE
    element_2_kind "circle"
    element_2_id_suffix "eye-l"
    element_2_cx -7  element_2_cy -103  element_2_r 4
    element_2_fill "#00e5ff"  element_2_opacity 0.9

    # RIGHT EYE
    element_3_kind "circle"
    element_3_id_suffix "eye-r"
    element_3_cx 7  element_3_cy -103  element_3_r 4
    element_3_fill "#00e5ff"  element_3_opacity 0.9

    # BODY — torso rectangle
    element_4_kind "rect"
    element_4_id_suffix "body"
    element_4_x -20  element_4_y -78  element_4_width 40  element_4_height 50
    element_4_rx 4
    element_4_fill "#6a6a7a"  element_4_stroke "#333344"  element_4_stroke_width 2

    # CHEST LIGHT — status indicator
    element_5_kind "circle"
    element_5_id_suffix "chest-light"
    element_5_cx 0  element_5_cy -55  element_5_r 5
    element_5_fill "#7dffb2"  element_5_opacity 0.85

    # LEFT ARM
    element_6_kind "rect"
    element_6_id_suffix "arm-l"
    element_6_x -32  element_6_y -76  element_6_width 11  element_6_height 42
    element_6_rx 3
    element_6_fill "#5a5a6a"  element_6_stroke "#333344"  element_6_stroke_width 1

    # RIGHT ARM
    element_7_kind "rect"
    element_7_id_suffix "arm-r"
    element_7_x 21  element_7_y -76  element_7_width 11  element_7_height 42
    element_7_rx 3
    element_7_fill "#5a5a6a"  element_7_stroke "#333344"  element_7_stroke_width 1

    # LEFT LEG
    element_8_kind "rect"
    element_8_id_suffix "leg-l"
    element_8_x -17  element_8_y -26  element_8_width 14  element_8_height 26
    element_8_rx 3
    element_8_fill "#5a5a6a"  element_8_stroke "#333344"  element_8_stroke_width 1

    # RIGHT LEG
    element_9_kind "rect"
    element_9_id_suffix "leg-r"
    element_9_x 3  element_9_y -26  element_9_width 14  element_9_height 26
    element_9_rx 3
    element_9_fill "#5a5a6a"  element_9_stroke "#333344"  element_9_stroke_width 1

    # STATE OVERRIDES
    # activated: eyes and chest light change to alert colors
    state_override_activated_eye_l_fill "#ff4040"
    state_override_activated_eye_r_fill "#ff4040"
    state_override_activated_chest_light_fill "#ff6600"
    state_override_activated_chest_light_r 7
    state_override_activated_chest_light_opacity 1.0

    # damaged: body darkened, chest light off
    state_override_damaged_body_fill "#3a3a4a"
    state_override_damaged_chest_light_opacity 0.0
    state_override_damaged_head_opacity 0.6
  ]

  # ==========================================================
  # TEMPLATE NODE 2: object.artifact — template:crystal-glow-v1
  # ==========================================================

  node [
    id 101
    kind "TemplateRecord"
    id_value "template:crystal-glow-v1"
    entity_subclass "object.artifact"
    version "v1"
    bbox_x -28  bbox_y -40  bbox_width 56  bbox_height 60
    parameterizable [ "fill_color" "scale" "opacity" "glow_color" "glow_intensity" ]
    appearance_states [ "default" "activated" ]
    note "Geometric crystal artifact. Faceted diamond form with glow. 60px tall at scale=1.0. Anchor at center-bottom. Requires filter def for glow. 'glowing_crystal' in default state; bright pulse in activated state."

    # REQUIRED DEF — glow gradient filter
    def_0_kind "filter"
    def_0_id_suffix "glow-filter"
    def_0_feGaussianBlur_stdDeviation 6
    def_0_feComposite_operator "over"
    def_0_note "Soft glow effect. Applied to the crystal body. Intensity controlled by glow_intensity param."

    # OUTER GLOW — large semi-transparent circle behind crystal
    element_0_kind "circle"
    element_0_id_suffix "glow-bg"
    element_0_cx 0  element_0_cy -20  element_0_r 28
    element_0_fill "#7df9ff"  element_0_opacity 0.18
    element_0_filter "url(#{entity_id}-glow-filter)"

    # CRYSTAL BODY — diamond/octagon (outer facet)
    element_1_kind "polygon"
    element_1_id_suffix "body"
    element_1_points "0,-40 22,-12 10,15 -10,15 -22,-12"
    element_1_fill "#7df9ff"  element_1_fill_opacity 0.65
    element_1_stroke "#00e5ff"  element_1_stroke_width 1.5

    # INNER FACET — lighter inner reflection
    element_2_kind "polygon"
    element_2_id_suffix "inner"
    element_2_points "0,-28 14,-8 6,8 -6,8 -14,-8"
    element_2_fill "#c0ffff"  element_2_fill_opacity 0.4

    # HIGHLIGHT — small bright triangle at top
    element_3_kind "polygon"
    element_3_id_suffix "highlight"
    element_3_points "0,-38 7,-22 -7,-22"
    element_3_fill "#ffffff"  element_3_fill_opacity 0.5

    # BASE STUB — small rectangle at base
    element_4_kind "rect"
    element_4_id_suffix "base"
    element_4_x -6  element_4_y 15  element_4_width 12  element_4_height 5
    element_4_rx 2
    element_4_fill "#4a9aaa"  element_4_opacity 0.7

    # STATE OVERRIDES
    # activated: intense glow, saturated fill, pulsing opacity
    state_override_activated_glow_bg_opacity 0.5
    state_override_activated_glow_bg_r 36
    state_override_activated_body_fill "#00ffff"
    state_override_activated_body_fill_opacity 0.85
    state_override_activated_body_stroke "#ffffff"
    state_override_activated_highlight_fill_opacity 0.9
  ]

  # ==========================================================
  # TEMPLATE NODE 3: environment.laboratory — template:laboratory-bg-v1
  # ==========================================================

  node [
    id 102
    kind "TemplateRecord"
    id_value "template:laboratory-bg-v1"
    entity_subclass "environment.laboratory"
    version "v1"
    bbox_x 0  bbox_y 0  bbox_width 640  bbox_height 360
    parameterizable [ "scale" "opacity" "lighting_state" ]
    appearance_states [ "standard" "red" "dim" ]
    note "Laboratory interior background. 640×360 at scale=1.0. Standard lighting: dark blue-grey tones, clinical. The 'lighting_state' param controls which lighting overlay is active — this is an environment parameter, not a panel parameter."

    # CEILING WALL — upper region
    element_0_kind "rect"
    element_0_id_suffix "ceiling"
    element_0_x 0  element_0_y 0  element_0_width 640  element_0_height 240
    element_0_fill "#15192a"

    # FLOOR — lower region
    element_1_kind "rect"
    element_1_id_suffix "floor"
    element_1_x 0  element_1_y 240  element_1_width 640  element_1_height 120
    element_1_fill "#1e2235"

    # FLOOR-WALL JUNCTION LINE
    element_2_kind "line"
    element_2_id_suffix "floor-line"
    element_2_x1 0  element_2_y1 240  element_2_x2 640  element_2_y2 240
    element_2_stroke "#2a3550"  element_2_stroke_width 2

    # HORIZONTAL GRID LINES (wall texture)
    element_3_kind "line"
    element_3_id_suffix "grid-h1"
    element_3_x1 0  element_3_y1 80  element_3_x2 640  element_3_y2 80
    element_3_stroke "#1e2a40"  element_3_stroke_width 1  element_3_opacity 0.6

    element_4_kind "line"
    element_4_id_suffix "grid-h2"
    element_4_x1 0  element_4_y1 160  element_4_x2 640  element_4_y2 160
    element_4_stroke "#1e2a40"  element_4_stroke_width 1  element_4_opacity 0.6

    # LEFT WALL PANEL (console/equipment panel)
    element_5_kind "rect"
    element_5_id_suffix "panel-l"
    element_5_x 60  element_5_y 30  element_5_width 110  element_5_height 160
    element_5_rx 3
    element_5_fill "#1a2235"  element_5_stroke "#253555"  element_5_stroke_width 1

    # LEFT PANEL INDICATOR LIGHTS
    element_6_kind "circle"
    element_6_id_suffix "panel-l-light1"
    element_6_cx 90  element_6_cy 55  element_6_r 4
    element_6_fill "#00e5ff"  element_6_opacity 0.7

    element_7_kind "circle"
    element_7_id_suffix "panel-l-light2"
    element_7_cx 110  element_7_cy 55  element_7_r 4
    element_7_fill "#7dffb2"  element_7_opacity 0.7

    element_8_kind "circle"
    element_8_id_suffix "panel-l-light3"
    element_8_cx 130  element_8_cy 55  element_8_r 4
    element_8_fill "#7dffb2"  element_8_opacity 0.5

    # RIGHT WALL PANEL
    element_9_kind "rect"
    element_9_id_suffix "panel-r"
    element_9_x 470  element_9_y 30  element_9_width 110  element_9_height 160
    element_9_rx 3
    element_9_fill "#1a2235"  element_9_stroke "#253555"  element_9_stroke_width 1

    # RIGHT PANEL INDICATOR LIGHTS
    element_10_kind "circle"
    element_10_id_suffix "panel-r-light1"
    element_10_cx 500  element_10_cy 55  element_10_r 4
    element_10_fill "#00e5ff"  element_10_opacity 0.7

    element_11_kind "circle"
    element_11_id_suffix "panel-r-light2"
    element_11_cx 520  element_11_cy 55  element_11_r 4
    element_11_fill "#7dffb2"  element_11_opacity 0.6

    # CEILING LIGHT STRIP (overhead fluorescent)
    element_12_kind "rect"
    element_12_id_suffix "ceiling-strip"
    element_12_x 220  element_12_y 10  element_12_width 200  element_12_height 8
    element_12_rx 2
    element_12_fill "#aaccff"  element_12_opacity 0.4

    # FLOOR DETAIL — subtle tile grid
    element_13_kind "line"
    element_13_id_suffix "floor-tile-1"
    element_13_x1 160  element_13_y1 240  element_13_x2 160  element_13_y2 360
    element_13_stroke "#252c40"  element_13_stroke_width 1  element_13_opacity 0.4

    element_14_kind "line"
    element_14_id_suffix "floor-tile-2"
    element_14_x1 320  element_14_y1 240  element_14_x2 320  element_14_y2 360
    element_14_stroke "#252c40"  element_14_stroke_width 1  element_14_opacity 0.4

    element_15_kind "line"
    element_15_id_suffix "floor-tile-3"
    element_15_x1 480  element_15_y1 240  element_15_x2 480  element_15_y2 360
    element_15_stroke "#252c40"  element_15_stroke_width 1  element_15_opacity 0.4

    # LIGHTING STATE OVERLAYS — applied as the topmost layer when lighting_state != 'standard'
    # These overlay elements are present in the template but have opacity=0 by default.
    # The scene assembly layer sets opacity based on the active lighting state.

    # RED ALERT OVERLAY
    element_16_kind "rect"
    element_16_id_suffix "lighting-red"
    element_16_x 0  element_16_y 0  element_16_width 640  element_16_height 360
    element_16_fill "#cc1100"  element_16_opacity 0
    element_16_note "opacity 0 → 0.28 on transition to 'red' state"

    # DIM OVERLAY
    element_17_kind "rect"
    element_17_id_suffix "lighting-dim"
    element_17_x 0  element_17_y 0  element_17_width 640  element_17_height 360
    element_17_fill "#000000"  element_17_opacity 0
    element_17_note "opacity 0 → 0.5 on transition to 'dim' state"

    # STATE OVERRIDES
    state_override_red_lighting_red_opacity 0.28
    state_override_red_panel_l_light1_fill "#ff2200"
    state_override_red_panel_r_light1_fill "#ff2200"
    state_override_red_ceiling_strip_fill "#ff4400"
    state_override_red_ceiling_strip_opacity 0.6
    state_override_dim_lighting_dim_opacity 0.5
    state_override_dim_ceiling_strip_opacity 0.1
  ]

  # ==========================================================
  # TEMPLATE NODE 4: gap placeholder — template:gap-placeholder-v1
  # ==========================================================

  node [
    id 103
    kind "TemplateRecord"
    id_value "template:gap-placeholder-v1"
    entity_subclass "gap"
    version "v1"
    bbox_x -30  bbox_y -60  bbox_width 60  bbox_height 60
    parameterizable [ "scale" "label_text" ]
    appearance_states [ "default" ]
    note "Universal placeholder for entities with generation.status=gap. Orange dashed bounding box + label. Never invisible — the absence of a visual is itself a declared state."

    element_0_kind "rect"
    element_0_id_suffix "bbox"
    element_0_x -30  element_0_y -60  element_0_width 60  element_0_height 60
    element_0_rx 4
    element_0_fill "none"  element_0_stroke "#ff6b35"  element_0_stroke_width 2
    element_0_stroke_dasharray "8 4"

    element_1_kind "text"
    element_1_id_suffix "label"
    element_1_x 0  element_1_y -25
    element_1_text_anchor "middle"  element_1_fill "#ff6b35"  element_1_font_size 11
    element_1_content "?"
    element_1_note "content is replaced with label_text param at instantiation time"
  ]

  # ==========================================================
  # CONSTRAINTS
  # ==========================================================

  constraint [
    name "template_id_is_immutable"
    predicate "field_immutable_after_declaration"
    arity 1
    scope "template_record"
    note "A template id once declared is never reused for a different template. Updates create new ids: 'template:robot-silhouette-v2'. Existing scene_entity declarations that pin to v1 are unaffected by v2."
    authority "declaration_only"
  ]

  constraint [
    name "asset_binding_locked_on_first_generation"
    predicate "locked_field_becomes_true"
    arity 1
    scope "asset_binding"
    note "When an asset_record is created for an entity_id with persistent_identity=true, the corresponding asset_binding.locked is set to true. No subsequent generation may replace asset_ref for that entity_id + appearance_state combination within the same scene. This is the technical enforcement of persistent identity."
    authority "declaration_only"
  ]

  constraint [
    name "template_elements_are_ordered_draw_sequence"
    predicate "element_order_is_z_order"
    arity 1
    scope "template_record"
    note "Template elements are drawn in declaration order: element_0 first (bottom of z-stack), last element on top. The environment template (template:laboratory-bg-v1) puts the lighting overlays last so they always appear above the structural elements."
    authority "declaration_only"
  ]

  constraint [
    name "state_overrides_augment_not_replace"
    predicate "override_is_additive"
    arity 1
    scope "template_record"
    note "State overrides apply attribute changes to named elements (by id_suffix) — they do not replace the entire element list. An element not referenced in state_overrides retains its base template values. This means 'activated' state only needs to declare the attributes that change, not the full element specification."
    authority "declaration_only"
  ]

  constraint [
    name "gap_placeholder_is_always_visible"
    predicate "opacity_not_zero"
    arity 1
    scope "template_record"
    note "template:gap-placeholder-v1 elements must never have opacity=0. The placeholder signals entity presence without resolved visual — making it invisible is semantically equivalent to removing the entity from the panel, which contradicts the declared panel composition."
    authority "declaration_only"
  ]

  # ==========================================================
  # OPERATORS
  # ==========================================================

  operator [
    name "LOOKUP_TEMPLATE"
    signature "entity.subclass → template_record | null"
    authority "declaration_only"
    note "Looks up template records by entity_subclass. Returns the highest available version if no specific version is pinned. Returns null if no template matches — caller must declare a gap. This registry does not infer templates from parent classes (character.robot does not fall back to character)."
  ]

  operator [
    name "REGISTER_ASSET"
    signature "generation_result → asset_record"
    authority "composition_only"
    note "Creates an asset_record from a fulfilled generation_request. Assigns asset_ref. If the entity has persistent_identity=true, calls LOCK_BINDING immediately. This operator runs after generation is complete — not at declaration time."
  ]

  operator [
    name "LOCK_BINDING"
    signature "entity_id + asset_ref → asset_binding"
    authority "composition_only"
    note "Creates an asset_binding with locked=true. After this call, no further generation may replace the asset_ref for this entity_id + appearance_state within this scene. LOCK_BINDING is called by REGISTER_ASSET when persistent_identity=true."
  ]

  # ==========================================================
  # VERTICAL SLICE STATUS
  # ==========================================================

  note "FIRST VERTICAL SLICE — template status:"
  note "  template:robot-silhouette-v1 (id=100): DECLARED. character.robot. 10 elements. 3 appearance states. Procedural generation route: OPEN (template exists, instantiation can proceed)."
  note "  template:crystal-glow-v1 (id=101): DECLARED. object.artifact. 5 elements + filter def. 2 appearance states. Procedural generation route: OPEN."
  note "  template:laboratory-bg-v1 (id=102): DECLARED. environment.laboratory. 18 elements including lighting overlays for standard/red/dim. Procedural generation route: OPEN."
  note "  template:gap-placeholder-v1 (id=103): DECLARED. Universal gap. 2 elements. Always available."
  note "GENERATION GAP CLOSED for procedural route: RESOLVE_VISUAL(character.robot) → LOOKUP_TEMPLATE → found template:robot-silhouette-v1 → INSTANTIATE_TEMPLATE → visual_spec.status=resolved."
  note "GENERATION GAP OPEN for model_request route: image_generation_only gate not wired. Status: declared."
  note "NEXT STEP: implement the SVG renderer that reads visual_spec.elements and produces actual SVG markup. The templates declare the structure; the renderer instantiates it into the DOM."
]
