graph [
  schema "gml-registry/1"
  graph_id "registry/gml-timeline-grammar"
  extension [ schema_id "kuhul.scene.timeline-grammar/1" owner "kuhul.scene" ]

  resolver [ scheme "kuhul" kind "node_addressable" ]
  resolver [ scheme "gml"   kind "whole_graph" ]

  requires [ schema_id "kuhul.scene.grammar/1"
             reason "scene_action, scene_panel, and action verb declarations are the inputs to timeline sequencing" ]
  requires [ schema_id "kuhul.scene.visual-grammar/1"
             reason "visual_spec and appearance_state changes are driven by timeline events" ]
  requires [ schema_id "kuhul.viewer.vector-bind/1"
             reason "z-activates timing is the easing curve model — Z-activation phase is the scene dramatic beat" ]

  # Pipeline position:
  # Scene Grammar (actions, panels) + Visual Grammar (visual_specs) → TIMELINE GRAMMAR (this contract)
  #   → animation_track per entity per panel
  #   → panel_transition sequence
  #   → scene-output.gml (render loop or comic layout)
  #
  # The timeline grammar does two things:
  #   1. Sequences: assigns scene_actions to time slots, respects declared durations,
  #      orders panel transitions.
  #   2. Animates: maps action verbs to keyframe templates, declares per-entity
  #      interpolation tracks, declares easing curves.
  #
  # Critical cross-reference: vector-bind.gml declared that Z-activation timing is the
  # easing curve. In scene terms: z-activates=Wo (BASEBALL-µ) means the environment
  # becomes dramatically active during the bind phase — in the robot scene, this is when
  # the robot enters the laboratory and the spatial field opens. z-activates=Sek means
  # the composition collapse — when the crystal activates and the lighting changes, all
  # prior branches converge to a single outcome. The timeline grammar makes this explicit:
  # each panel has a declared dramatic_beat that maps to a Z-activation phase.

  # ==========================================================
  # CONTRACTS
  # ==========================================================

  contract [ name "timeline_declaration"
             required "scene_id" required "total_duration_ms" required "panels" required "mode" ]

  contract [ name "panel_timeline"
             required "panel_id" required "start_ms" required "duration_ms"
             required "entity_tracks" required "dramatic_beat" ]

  contract [ name "entity_track"
             required "entity_id" required "keyframes" ]

  contract [ name "keyframe"
             required "t_ratio" required "properties" ]

  contract [ name "panel_transition"
             required "from_panel" required "to_panel" required "type" required "duration_ms" ]

  contract [ name "action_timing"
             required "action_id" required "panel_id" required "t_start_ratio" required "t_end_ratio" ]

  contract [ name "easing_function"
             required "name" required "curve" ]

  # ==========================================================
  # FIELDS — timeline_declaration
  # ==========================================================

  field [ name "scene_id"          type "string"  applies_to "timeline_declaration" ]
  field [ name "total_duration_ms" type "integer" applies_to "timeline_declaration"
          note "Sum of all panel durations plus transition durations. For comic mode: total_duration_ms is a playback recommendation, not a constraint." ]
  field [ name "panels"            type "array"   applies_to "timeline_declaration"
          note "Ordered list of panel_timeline declarations. Order is the narrative order — panel 1 before panel 2 before panel 3." ]
  field [ name "mode"              type "enum"    applies_to "timeline_declaration"
          values "linear" "event_driven"
          note "linear: panels play in declared order at declared durations. Used for reel and animated_comic output. event_driven: panels transition on declared trigger events, not on duration expiry. Used for game_scene output." ]
  field [ name "loop"              type "boolean" applies_to "timeline_declaration"
          default false
          note "When true: after the final panel completes, the timeline returns to panel 1. Used for looping reels." ]

  # ==========================================================
  # FIELDS — panel_timeline
  # ==========================================================

  field [ name "panel_id"      type "string"  applies_to "panel_timeline" ]
  field [ name "start_ms"      type "integer" applies_to "panel_timeline"
          note "Absolute start time in ms from scene start. Computed by SEQUENCE_ACTIONS: sum of all prior panel durations and transition durations." ]
  field [ name "duration_ms"   type "integer" applies_to "panel_timeline"
          note "Panel display duration in ms. For animated_comic: how long this panel is visible before transition. For reel: how long the panel timeline plays before next panel begins." ]
  field [ name "entity_tracks" type "array"   applies_to "panel_timeline"
          note "One entity_track per entity_id present in this panel. Entities not in entities_present have no track in this panel." ]
  field [ name "transitions"   type "array"   applies_to "panel_timeline"
          note "Panel transitions from this panel to the next. Usually one transition. Can be empty for the last panel." ]
  field [ name "dramatic_beat" type "enum"    applies_to "panel_timeline"
          values "establish" "build" "peak" "resolve" "hold"
          note "The dramatic beat of this panel in the narrative sequence. Maps to Z-activation phases: establish=Pop, build=Wo (Z activates here for BASEBALL-µ), peak=Yax/Sek (Z activates here for JOKE-µ / crystal activation), resolve=Ch'en, hold=Xul. The dramatic_beat governs default easing: establish=ease-in, build=linear, peak=ease-out, resolve=ease-in-out, hold=hold." ]

  # ==========================================================
  # FIELDS — entity_track
  # ==========================================================

  field [ name "entity_id"  type "string" applies_to "entity_track" ]
  field [ name "keyframes"  type "array"  applies_to "entity_track"
          note "Ordered keyframe declarations. t_ratio=0 is the panel's start_ms; t_ratio=1 is start_ms + duration_ms. The renderer interpolates between keyframes." ]
  field [ name "easing"     type "ref:easing_function" applies_to "entity_track"
          default "ease-in-out"
          note "Default easing for all inter-keyframe interpolations in this track. Can be overridden per keyframe pair." ]
  field [ name "verb_template" type "string" applies_to "entity_track"
          note "Optional: the ActionVerb name whose keyframe template was applied to generate this track. Used for debugging and for re-generating the track if the template changes." ]

  # ==========================================================
  # FIELDS — keyframe
  # ==========================================================

  field [ name "t_ratio"    type "float" applies_to "keyframe"
          note "Time within the panel timeline, 0.0 to 1.0. 0.0 = panel start, 1.0 = panel end." ]
  field [ name "properties" type "object" applies_to "keyframe"
          note "Entity visual properties at this t_ratio. Supported properties: { x, y, opacity, scale, rotation, appearance_state, fill_override }. x and y are scene coordinates. appearance_state changes trigger visual_spec state_overrides to be applied." ]
  field [ name "easing_to_next" type "string" applies_to "keyframe"
          note "Easing from this keyframe to the next. Overrides entity_track.easing for this specific segment. Values: same as easing_function.name." ]

  # ==========================================================
  # FIELDS — panel_transition
  # ==========================================================

  field [ name "from_panel"  type "string" applies_to "panel_transition" ]
  field [ name "to_panel"    type "string" applies_to "panel_transition" ]
  field [ name "type"        type "enum"   applies_to "panel_transition"
          values "cut" "dissolve" "wipe_right" "wipe_left" "wipe_up" "panel_slide" "iris"
          note "cut: instantaneous (0ms, default for comic mode). dissolve: cross-fade. wipe_right/left/up: geometric reveal. panel_slide: next panel enters from right edge. iris: circular reveal from center." ]
  field [ name "duration_ms" type "integer" applies_to "panel_transition"
          note "Transition duration in ms. cut = 0. dissolve = 300–500ms typical. Used by the reel renderer to allocate transition frames." ]

  # ==========================================================
  # FIELDS — action_timing
  # ==========================================================

  field [ name "action_id"      type "string" applies_to "action_timing" ]
  field [ name "panel_id"       type "string" applies_to "action_timing" ]
  field [ name "t_start_ratio"  type "float"  applies_to "action_timing"
          note "Panel-relative start time for this action. 0.0 = panel start. Usually 0.0 for the primary action of a panel." ]
  field [ name "t_end_ratio"    type "float"  applies_to "action_timing"
          note "Panel-relative end time. 1.0 = panel end. Usually 1.0 for the primary action." ]

  # ==========================================================
  # FIELDS — easing_function
  # ==========================================================

  field [ name "name"   type "string" applies_to "easing_function" ]
  field [ name "curve"  type "string" applies_to "easing_function"
          note "CSS cubic-bezier notation or named curve. 'linear' = cubic-bezier(0,0,1,1). 'ease-in' = cubic-bezier(0.4,0,1,1). 'ease-out' = cubic-bezier(0,0,0.6,1). 'ease-in-out' = cubic-bezier(0.4,0,0.6,1). 'spring' = tension/friction-based, implemented as approximated bezier." ]

  # ==========================================================
  # NODE TYPES — easing functions
  # ==========================================================

  node [ id 1  kind "EasingFunction"  name "linear"
         curve "cubic-bezier(0,0,1,1)"
         use_for "constant-speed movement, opacity fades" ]

  node [ id 2  kind "EasingFunction"  name "ease-in"
         curve "cubic-bezier(0.4,0,1,1)"
         use_for "entity entering frame from rest; establish beat" ]

  node [ id 3  kind "EasingFunction"  name "ease-out"
         curve "cubic-bezier(0,0,0.6,1)"
         use_for "entity arriving at position; peak beat" ]

  node [ id 4  kind "EasingFunction"  name "ease-in-out"
         curve "cubic-bezier(0.4,0,0.6,1)"
         use_for "natural movement arcs; default for most entity_tracks" ]

  node [ id 5  kind "EasingFunction"  name "hold"
         curve "steps(1, end)"
         use_for "appearance_state changes: instant switch at t_ratio; no interpolation" ]

  node [ id 6  kind "EasingFunction"  name "spring"
         curve "cubic-bezier(0.34,1.56,0.64,1)"
         use_for "overshoot-and-settle for pick_up and activate arrivals" ]

  # ==========================================================
  # NODE TYPES — action verb keyframe templates
  # Each template declares the canonical keyframe sequence for that verb.
  # SEQUENCE_ACTIONS uses these to generate entity_tracks from scene_actions.
  # t_ratio values are relative to the action's declared duration.
  # ==========================================================

  node [ id 10  kind "VerbKeyframeTemplate"  name "enter"
         acting_entity_id "{actor}"
         default_easing "ease-in"
         note "Actor enters the scene from off-screen. For panel_1 of robot_scenario: robot_001 starts off-screen left, walks to center-foreground."

         keyframe_0_t_ratio 0.0
         keyframe_0_x -80  keyframe_0_y "{scene_floor_y}"
         keyframe_0_opacity 0.0

         keyframe_1_t_ratio 0.15
         keyframe_1_x -40  keyframe_1_y "{scene_floor_y}"
         keyframe_1_opacity 1.0
         keyframe_1_note "fade in as entity crosses the near edge of frame"

         keyframe_2_t_ratio 1.0
         keyframe_2_x "{target_x}"  keyframe_2_y "{scene_floor_y}"
         keyframe_2_opacity 1.0
         keyframe_2_easing_to_next "ease-in-out"
         keyframe_2_note "arrive at declared position inside environment"
  ]

  node [ id 11  kind "VerbKeyframeTemplate"  name "pick_up"
         acting_entity_id "{actor}"
         target_entity_id "{target}"
         default_easing "ease-in-out"
         note "Actor reaches for and grasps target. Target follows actor's arm position after grasp."

         # Actor: reach toward target
         keyframe_0_t_ratio 0.0
         keyframe_0_entity "{actor}"  keyframe_0_x "{actor_start_x}"  keyframe_0_y "{actor_start_y}"

         keyframe_1_t_ratio 0.6
         keyframe_1_entity "{actor}"  keyframe_1_x "{target_x}"  keyframe_1_y "{target_y_above}"
         keyframe_1_note "actor arm extended toward target"
         keyframe_1_easing_to_next "spring"

         keyframe_2_t_ratio 0.75
         keyframe_2_entity "{actor}"  keyframe_2_x "{target_x}"  keyframe_2_y "{target_y_above}"
         keyframe_2_note "grasp achieved — holds relationship created at this t_ratio"

         keyframe_3_t_ratio 1.0
         keyframe_3_entity "{actor}"  keyframe_3_x "{actor_start_x}"  keyframe_3_y "{actor_start_y}"
         keyframe_3_note "actor returns to neutral position holding target"

         # Target: follows actor after grasp (t_ratio >= 0.75)
         target_keyframe_0_t_ratio 0.0
         target_keyframe_0_x "{target_start_x}"  target_keyframe_0_y "{target_start_y}"
         target_keyframe_0_opacity 1.0

         target_keyframe_1_t_ratio 0.75
         target_keyframe_1_x "{target_start_x}"  target_keyframe_1_y "{target_start_y}"
         target_keyframe_1_note "stationary until grasp"

         target_keyframe_2_t_ratio 1.0
         target_keyframe_2_x "{actor_hold_x}"  target_keyframe_2_y "{actor_hold_y}"
         target_keyframe_2_note "target has moved to actor's hold position"
  ]

  node [ id 12  kind "VerbKeyframeTemplate"  name "activate"
         acting_entity_id "{actor}"
         target_entity_id "{target}"
         default_easing "linear"
         note "Actor activates target. Target changes appearance_state. Declared effects fire (lighting, particles, etc.)."

         # Actor: minimal movement — contact is already established by prior pick_up
         keyframe_0_t_ratio 0.0
         keyframe_0_entity "{actor}"  keyframe_0_appearance_state "default"

         keyframe_1_t_ratio 0.1
         keyframe_1_entity "{actor}"  keyframe_1_appearance_state "activated"
         keyframe_1_easing_to_next "hold"
         keyframe_1_note "actor state changes at contact — instant via hold easing"

         # Target: state change + scale pulse
         target_keyframe_0_t_ratio 0.0
         target_keyframe_0_entity "{target}"  target_keyframe_0_appearance_state "default"
         target_keyframe_0_scale 1.0

         target_keyframe_1_t_ratio 0.1
         target_keyframe_1_entity "{target}"  target_keyframe_1_appearance_state "activated"
         target_keyframe_1_scale 1.0
         target_keyframe_1_easing_to_next "hold"

         target_keyframe_2_t_ratio 0.15
         target_keyframe_2_entity "{target}"  target_keyframe_2_scale 1.25
         target_keyframe_2_easing_to_next "spring"
         target_keyframe_2_note "activation pulse: brief scale-up"

         target_keyframe_3_t_ratio 0.4
         target_keyframe_3_entity "{target}"  target_keyframe_3_scale 1.0
         target_keyframe_3_note "settle back to normal scale"

         # Effects: declared effects from action.effects fire at t_ratio=0.1
         effect_timing_t_ratio 0.1
         effect_note "scene_action.effects fire at this t_ratio. For lighting_change: environment overlay opacity begins transitioning at this point."
  ]

  node [ id 13  kind "VerbKeyframeTemplate"  name "observe"
         acting_entity_id "{actor}"
         default_easing "ease-out"
         note "Actor faces target and holds orientation. Minimal spatial change — this is a reactive beat."

         keyframe_0_t_ratio 0.0
         keyframe_0_entity "{actor}"  keyframe_0_x "{actor_x}"  keyframe_0_y "{actor_y}"

         keyframe_1_t_ratio 0.3
         keyframe_1_entity "{actor}"  keyframe_1_rotation "{toward_target_angle}"
         keyframe_1_note "actor orientation rotates toward target"

         keyframe_2_t_ratio 1.0
         keyframe_2_entity "{actor}"  keyframe_2_rotation "{toward_target_angle}"
         keyframe_2_note "hold orientation for panel duration"
  ]

  node [ id 14  kind "VerbKeyframeTemplate"  name "transform"
         note "Environment-driven state change. No actor keyframes. Effects fire at t_ratio=0.0."

         target_keyframe_0_t_ratio 0.0
         target_keyframe_0_entity "{target}"  target_keyframe_0_appearance_state "{from_state}"

         target_keyframe_1_t_ratio 0.0
         target_keyframe_1_entity "{target}"  target_keyframe_1_appearance_state "{to_state}"
         target_keyframe_1_easing_to_next "hold"

         effect_timing_t_ratio 0.0
  ]

  # ==========================================================
  # CONSTRAINTS
  # ==========================================================

  constraint [
    name "entity_track_covers_full_panel_duration"
    predicate "first_keyframe_t_zero_last_t_one"
    arity 1
    scope "entity_track"
    note "Every entity_track must have a keyframe at t_ratio=0.0 (panel start state) and t_ratio=1.0 (panel end state). This ensures the renderer always has a defined visual state for the entity at any point in the panel timeline. An entity that is stationary across the whole panel still needs both endpoints declared."
    authority "declaration_only"
  ]

  constraint [
    name "appearance_state_change_uses_hold_easing"
    predicate "easing_hold_on_state_change"
    arity 1
    scope "keyframe"
    note "A keyframe that changes appearance_state must use easing_to_next='hold' (or be the final keyframe). Appearance state changes are discrete, not interpolated — there is no visual state between 'default' and 'activated'. Attempting to interpolate an appearance_state change produces undefined behavior in the renderer."
    authority "declaration_only"
  ]

  constraint [
    name "effects_fire_before_panel_end"
    predicate "effect_timing_t_lt_one"
    arity 1
    scope "entity_track"
    note "scene_action.effects must fire at t_ratio < 1.0. Effects that fire at t_ratio=1.0 (panel end) are indistinguishable from the start of the next panel and must be declared as the initial state of the next panel instead."
    authority "declaration_only"
  ]

  constraint [
    name "dramatic_beat_matches_z_activation"
    predicate "beat_phase_correspondence"
    arity 1
    scope "panel_timeline"
    note "The dramatic_beat maps to the vector-bind Z-activation phase: establish=Pop, build=Wo, peak=Sek, resolve=Ch'en, hold=Xul. For the robot scenario: panel_1 dramatic_beat=establish (robot enters, Z dormant), panel_2 dramatic_beat=build (crystal found, Z activates at Wo — competing paths open), panel_3 dramatic_beat=peak (crystal activates, Z at Sek — all paths collapse to one outcome). This is the scene-grammar expression of the vector-bind easing curve model."
    authority "declaration_only"
  ]

  constraint [
    name "transition_duration_adds_to_total"
    predicate "total_duration_includes_transitions"
    arity 1
    scope "timeline_declaration"
    note "total_duration_ms = sum(panel.duration_ms) + sum(transition.duration_ms). The timeline_declaration is invalid if total_duration_ms does not equal this sum. SEQUENCE_ACTIONS computes this automatically."
    authority "declaration_only"
  ]

  constraint [
    name "event_driven_mode_requires_trigger_declarations"
    predicate "game_triggers_declared"
    arity 1
    scope "timeline_declaration"
    note "mode=event_driven requires each panel_transition to declare a trigger event (not a duration). A panel_transition with duration_ms but no trigger is a linearization and belongs in mode=linear. This prevents the game_scene mode from silently degrading to a linear playback."
    authority "declaration_only"
  ]

  # ==========================================================
  # OPERATORS
  # ==========================================================

  operator [
    name "SEQUENCE_ACTIONS"
    signature "scene_declaration → timeline_declaration"
    authority "declaration_only"
    note "Builds the full timeline_declaration from the scene_declaration. For each panel: assigns start_ms (cumulative sum of prior panels + transitions), infers dramatic_beat from panel position and action verb, instantiates VerbKeyframeTemplates for each action to produce entity_tracks. For game mode: maps panel transitions to trigger events declared in scene_action.effects."
  ]

  operator [
    name "INSTANTIATE_KEYFRAMES"
    signature "VerbKeyframeTemplate + scene_action + entity_positions → entity_track"
    authority "declaration_only"
    note "Substitutes the template's placeholder variables ({actor}, {target_x}, {scene_floor_y}, etc.) with actual values from the scene_action and current entity position declarations. Returns a concrete entity_track with all t_ratio and property values resolved. This operator runs at timeline compile time, not at render time."
  ]

  operator [
    name "INTERPOLATE"
    signature "entity_track + t_ms → properties"
    authority "render_only"
    note "Given an entity_track and an absolute time in ms, returns the interpolated property values at that moment. Uses the declared easing_function for each keyframe segment. This is the render-time operation — it runs every frame in the render loop. Its authority is render_only because it drives the renderer directly."
  ]

  operator [
    name "APPLY_TRANSITION"
    signature "panel_transition + t_ratio → compositor_state"
    authority "render_only"
    note "Computes the compositor blend state for a panel transition at a given t_ratio. For dissolve: returns { from_panel_opacity: 1-t, to_panel_opacity: t }. For wipe_right: returns { clip_x: t * scene_width }. The compositor applies this state to the two panel layers."
  ]

  # ==========================================================
  # WORKED EXAMPLE — robot scenario timeline
  # ==========================================================

  note "TIMELINE — robot_scenario (scene_id: robot_scenario_001)"
  note "  total_duration_ms: 7300 (panel_1=2000 + trans_1=300 + panel_2=1500 + trans_2=300 + panel_3=2000 + trans_end=0 + extra=1200)"
  note "  mode: linear (animated_comic/reel); event_driven variant available for game_scene"

  note "PANEL_1 timeline: panel_1 | start_ms=0 | duration_ms=2000 | dramatic_beat=establish"
  note "  robot_001 track (enter verb template):"
  note "    t=0.0: x=-80, y=180, opacity=0.0"
  note "    t=0.15: x=-40, y=180, opacity=1.0  [fade in at frame edge]"
  note "    t=1.0: x=200, y=180, opacity=1.0   [arrived center-left foreground]"
  note "    easing: ease-in"
  note "  laboratory_001 track: stationary throughout — establish its full background"
  note "    t=0.0: appearance_state=standard, opacity=1.0"
  note "    t=1.0: appearance_state=standard, opacity=1.0"
  note "  transition: panel_1 → panel_2 | type=dissolve | duration_ms=300"

  note "PANEL_2 timeline: panel_2 | start_ms=2300 | duration_ms=1500 | dramatic_beat=build"
  note "  robot_001 track (pick_up verb template):"
  note "    t=0.0: x=200, y=180 [carry forward from panel_1 end]"
  note "    t=0.6: x=320, y=160 [arm extended to crystal position]  easing: ease-in-out"
  note "    t=0.75: x=320, y=160 [grasp — holds relationship created]"
  note "    t=1.0: x=200, y=180 [returned to position, crystal held]  easing: spring"
  note "  crystal_001 track (target in pick_up template):"
  note "    t=0.0: x=320, y=160, opacity=1.0 [stationary until grasp]"
  note "    t=0.75: x=320, y=160 [grasp moment — no movement yet]"
  note "    t=1.0: x=200, y=155 [attached to robot hold position]  easing: ease-in-out"
  note "  transition: panel_2 → panel_3 | type=cut | duration_ms=0"

  note "PANEL_3 timeline: panel_3 | start_ms=3800 | duration_ms=2000 | dramatic_beat=peak"
  note "  crystal_001 track (activate verb template, target):"
  note "    t=0.0: appearance_state=default, scale=1.0"
  note "    t=0.1: appearance_state=activated [hold easing — instant state change]"
  note "    t=0.15: scale=1.25  [activation pulse up]  easing: spring"
  note "    t=0.4: scale=1.0    [settle]"
  note "    t=1.0: scale=1.0, appearance_state=activated"
  note "  robot_001 track (activate verb template, actor):"
  note "    t=0.0: appearance_state=default"
  note "    t=0.1: appearance_state=activated [hold easing]"
  note "    t=1.0: appearance_state=activated [holds — reacting to light change]"
  note "  laboratory_001 track (lighting state transition):"
  note "    t=0.0: appearance_state=standard, lighting-red overlay opacity=0"
  note "    t=0.1: lighting transition begins"
  note "    t=0.5: lighting-red overlay opacity=0.28  [800ms transition / 2000ms panel = t=0.5 end]"
  note "    t=1.0: appearance_state=red, lighting-red overlay opacity=0.28"
  note "  Z-ACTIVATION NOTE: panel_3 dramatic_beat=peak corresponds to Z-activates=Sek (JOKE-µ / crystal_activation). This is the collapse point: all prior competing scene interpretations (did the robot find a tool? a weapon? a data crystal?) converge to one outcome (a glowing artifact that activates the laboratory alert). The timeline peak IS the Sek collapse."
]
