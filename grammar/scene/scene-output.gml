graph [
  schema "gml-registry/1"
  graph_id "registry/gml-scene-output"
  extension [ schema_id "kuhul.scene.output/1" owner "kuhul.scene" ]

  resolver [ scheme "kuhul" kind "node_addressable" ]
  resolver [ scheme "gml"   kind "whole_graph" ]

  requires [ schema_id "kuhul.scene.grammar/1"
             reason "scene_declaration, scene_panel, scene_entity are the scene graph this contract projects" ]
  requires [ schema_id "kuhul.scene.visual-grammar/1"
             reason "visual_spec and channel_assignment drive the compositor" ]
  requires [ schema_id "kuhul.scene.timeline-grammar/1"
             reason "timeline_declaration is the animation source for reel and animated_comic modes" ]
  requires [ schema_id "kuhul.viewer.vector-bind/1"
             reason "scene-compositor is a separate feColorMatrix from #semantic-proj; both pull from the same Sek 5-tuple but write to different filter targets" ]

  # Pipeline position:
  # Scene Grammar + Visual Grammar + Asset Registry + Timeline Grammar → SCENE OUTPUT (this contract)
  #   → projects the composed scene graph into a chosen output mode
  #   → animated_comic: SVG panel grid with borders, captions, CSS animation
  #   → reel: single-viewport SVG frame loop driven by requestAnimationFrame
  #   → game_scene: interactive SVG with declared state graph and event handlers
  #   → single_panel: one SVG composition at a declared camera framing
  #   → storyboard: static panel sequence, no animation (pre-vis/planning)
  #
  # Central architectural principle: THE SCENE GRAPH IS THE SOURCE OF TRUTH.
  # Every output mode is a different projection of the same underlying data:
  # - same scene_declaration (same entity_ids, same relationships)
  # - same visual_specs (same SVG templates)
  # - same timeline_declaration (same keyframe data — used or ignored per mode)
  # The mode governs HOW the graph is displayed, not what is in it.
  #
  # Compositor separation:
  # - #semantic-proj (viewer/index.html) — feColorMatrix on the triangle lattice SVG.
  #   Shows WHERE in semantic space the conversation is.
  # - #scene-compositor (this contract) — feColorMatrix on the generated scene viewport.
  #   Tints scene CONTENT based on the same Sek 5-tuple channel values.
  # These are two separate filter applications on two separate SVG layers.
  # They share input (the channel values from renderVectorBind) but write to different targets.
  #
  # Authority reminder: scene output is in the Xul phase (emit). It may read the full
  # composed scene graph and timeline. It may not modify entity_id, appearance_state,
  # or any scene_grammar field. It is projection only.

  # ==========================================================
  # CONTRACTS
  # ==========================================================

  contract [ name "output_declaration"
             required "scene_id" required "mode" required "scene_ref" ]

  contract [ name "panel_layout"
             required "layout_type" required "panel_count" required "canvas_width" required "canvas_height" ]

  contract [ name "comic_panel"
             required "panel_id" required "x" required "y" required "width" required "height"
             required "border_style" required "caption" ]

  contract [ name "reel_config"
             required "fps" required "loop" required "viewport_width" required "viewport_height" ]

  contract [ name "game_config"
             required "initial_panel" required "event_handlers" ]

  contract [ name "compositor_hook"
             required "filter_id" required "target_layer" required "channel_source" required "authority" ]

  # ==========================================================
  # FIELDS — output_declaration
  # ==========================================================

  field [ name "scene_id"       type "string"           applies_to "output_declaration" ]
  field [ name "mode"           type "ref:OutputMode"   applies_to "output_declaration" ]
  field [ name "scene_ref"      type "string"           applies_to "output_declaration"
          note "Reference to the scene_declaration that this output projects. The scene_ref must resolve to a completed scene_declaration with status=compiled. Output cannot be generated from a pending or gap-containing scene." ]
  field [ name "timeline_ref"   type "string"           applies_to "output_declaration"
          note "Reference to the timeline_declaration for this scene. Required for animated_comic and reel modes. Optional for storyboard and single_panel (which use t_ratio=1.0 final states). Not used for game_scene (which uses event_handlers instead)." ]
  field [ name "compositor_ref" type "string"           applies_to "output_declaration"
          note "Reference to the compositor_hook declaration. If absent, the scene renders without semantic color tinting. The compositor is optional — a valid comic output can exist without it, but the scene will not be semantically colorized." ]
  field [ name "output_id"      type "string"           applies_to "output_declaration"
          note "Stable output identifier. Used to address this output projection in the DOM (e.g., SVG container id). Must be unique within the page." ]

  # ==========================================================
  # FIELDS — panel_layout
  # ==========================================================

  field [ name "layout_type"    type "ref:LayoutType"   applies_to "panel_layout" ]
  field [ name "panel_count"    type "integer"          applies_to "panel_layout" ]
  field [ name "canvas_width"   type "integer"          applies_to "panel_layout"
          note "Total SVG width in px. For animated_comic: 640 default." ]
  field [ name "canvas_height"  type "integer"          applies_to "panel_layout"
          note "Total SVG height in px. For animated_comic: includes panel_height + caption_height + margins. For single_panel: matches scene viewport." ]
  field [ name "gutter_px"      type "integer"          applies_to "panel_layout"
          default 10
          note "Pixel gap between panels (horizontal for strip, vertical for column, both for grid). Also used as outer margin." ]
  field [ name "caption_height_px" type "integer"       applies_to "panel_layout"
          default 50
          note "Height reserved below each panel for caption text. Set to 0 for no captions." ]
  field [ name "border_width_px"   type "integer"       applies_to "panel_layout"
          default 2
          note "Panel border stroke width in px." ]

  # ==========================================================
  # FIELDS — comic_panel
  # ==========================================================

  field [ name "panel_id"      type "string"  applies_to "comic_panel" ]
  field [ name "x"             type "integer" applies_to "comic_panel"
          note "Panel origin x in px within the output canvas. Computed by RENDER_PANEL from panel_layout." ]
  field [ name "y"             type "integer" applies_to "comic_panel"
          note "Panel origin y in px. Computed by RENDER_PANEL." ]
  field [ name "width"         type "integer" applies_to "comic_panel"
          note "Panel width in px. For 3-panel horizontal strip: (canvas_width - 4 * gutter_px) / 3." ]
  field [ name "height"        type "integer" applies_to "comic_panel"
          note "Panel height in px, excluding caption area." ]
  field [ name "border_style"  type "object"  applies_to "comic_panel"
          note "{ stroke: color, stroke_width: px, fill: 'none' }. Default: { stroke: '#3a3f5a', stroke_width: 2, fill: 'none' }." ]
  field [ name "caption"       type "object"  applies_to "comic_panel"
          note "{ text: string, x: px_within_panel, y: px_below_panel, font_size: px, fill: color }. text is taken from scene_panel.caption if declared; empty string if no caption. Never null." ]
  field [ name "clip_path_id"  type "string"  applies_to "comic_panel"
          note "DOM id of the clipPath element that constrains entity renders to the panel boundary. Format: '{output_id}-panel-{panel_index}-clip'." ]
  field [ name "entity_layer"  type "string"  applies_to "comic_panel"
          note "DOM id of the SVG <g> that contains all entity elements for this panel. Format: '{output_id}-panel-{panel_index}-entities'." ]

  # ==========================================================
  # FIELDS — reel_config
  # ==========================================================

  field [ name "fps"             type "integer" applies_to "reel_config"
          default 24
          note "Frames per second for the requestAnimationFrame render loop. 24 for cinematic feel; 30 for standard; 60 for smooth. The timeline_declaration's total_duration_ms drives playback duration, not frame count." ]
  field [ name "loop"            type "boolean" applies_to "reel_config"
          default false
          note "If true: when the timeline reaches total_duration_ms, it resets to t=0 and continues. If false: the reel pauses at the final frame." ]
  field [ name "viewport_width"  type "integer" applies_to "reel_config"
          default 640 ]
  field [ name "viewport_height" type "integer" applies_to "reel_config"
          default 360 ]
  field [ name "controls"        type "boolean" applies_to "reel_config"
          default false
          note "If true: render play/pause/scrub controls below the viewport. For game_scene, controls are replaced by game_config.event_handlers." ]

  # ==========================================================
  # FIELDS — game_config
  # ==========================================================

  field [ name "initial_panel"   type "string"  applies_to "game_config"
          note "The panel_id that the game starts in. Must be a panel_id from the scene_declaration. The game begins with all entities at their t_ratio=0 positions for this panel." ]
  field [ name "event_handlers"  type "array"   applies_to "game_config"
          note "List of declared event_handler objects: { trigger: event_name, from_panel: id, to_panel: id, entity_state_changes: [...], transition: panel_transition }. trigger is a declared game event name from scene_action.effects. The event_handler fires when the user action that maps to trigger occurs." ]
  field [ name "win_condition"   type "object"  applies_to "game_config"
          note "{ type: 'panel_reached' | 'state_set', panel_id: id, entity_id: id, appearance_state: state }. Optional. If absent, the game has no win state — it's exploratory." ]
  field [ name "fail_condition"  type "object"  applies_to "game_config"
          note "Same structure as win_condition. Optional." ]

  # ==========================================================
  # FIELDS — compositor_hook
  # ==========================================================

  field [ name "filter_id"       type "string"  applies_to "compositor_hook"
          note "DOM id of the SVG <filter> element. Must be unique in the document. Recommended: '{output_id}-compositor'." ]
  field [ name "target_layer"    type "string"  applies_to "compositor_hook"
          note "DOM id of the SVG <g> element that the filter is applied to. For animated_comic: the panel-container group. For reel: the scene viewport group. This is NOT the semantic-overlay group (which uses #semantic-proj). These are separate targets." ]
  field [ name "channel_source"  type "enum"    applies_to "compositor_hook"
          values "sek_5tuple" "explicit_values"
          note "sek_5tuple: channel values (R=proposed, G=competing, B=context, A=delta) are read from the current Sek 5-tuple at render time by calling renderVectorBind(). explicit_values: a static matrix is declared. Default: sek_5tuple." ]
  field [ name "authority"       type "enum"    applies_to "compositor_hook"
          values "render_only"
          note "The compositor_hook is always render_only. Its matrix values are computed at render time, not at declaration time. No other authority value is valid for a compositor_hook." ]
  field [ name "matrix_formula"  type "string"  applies_to "compositor_hook"
          note "Declares HOW the channel values map to a feColorMatrix. The scene compositor tints color channels while preserving element alpha: R-channel tinted by proposed, G-channel by competing, B-channel by context. The A channel is NOT modified — unlike #semantic-proj, scene content has fully opaque fills and must stay visible. Formula: 'channel_tint_preserve_alpha'. The actual matrix is: [ 1-G*0.2+R*0.3, 0, 0, 0, 0 | 0, 1-R*0.2+G*0.2, 0, 0, 0 | 0, 0, 1-R*0.2+B*0.3, 0, 0 | 0, 0, 0, 1, 0 ] — a mild semantic tint that leaves content legible." ]

  # ==========================================================
  # NODE TYPES — output modes
  # ==========================================================

  node [ id 1  kind "OutputMode"  name "animated_comic"
         description "SVG panel grid with borders, captions, and CSS/SVG animation driven by timeline_declaration. The canonical KNUMATIC output mode for the robot/laboratory/crystal scenario."
         panel_layout_required true
         timeline_required true
         compositor_optional true
         note "The panel grid is a single SVG element. Each panel is a <g> with a clipPath, border rect, entity layer, and caption text element. Animation is applied via CSS animation or SVG <animate> elements generated from the entity_tracks. For 3-panel horizontal strip: panels are equally wide, left-to-right, with gutter between them and an outer margin. Panel transitions use CSS transitions or SVG animateTransform." ]

  node [ id 2  kind "OutputMode"  name "reel"
         description "Single-viewport SVG frame loop. All panels share one viewport; requestAnimationFrame advances t_ms and INTERPOLATE computes entity positions every frame. Panel transitions drive scene changes within the single viewport."
         panel_layout_required false
         timeline_required true
         compositor_optional true
         note "The reel viewport is a single SVG element. At each frame, the renderer: 1) computes current panel from t_ms vs. timeline start/end, 2) calls INTERPOLATE(entity_track, t_ms) for every visible entity, 3) updates SVG element attributes (cx, cy, opacity, transform, fill), 4) calls APPLY_TRANSITION if currently in a panel transition, 5) calls renderVectorBind to update compositor channel values. The reel loop is the innermost execution loop — it is render_only." ]

  node [ id 3  kind "OutputMode"  name "game_scene"
         description "Interactive SVG with a declared state graph. Entity positions are discrete states, not interpolated paths. User events trigger declared state transitions."
         panel_layout_required false
         timeline_required false
         compositor_optional true
         note "The game viewport is a single SVG with JavaScript event listeners attached to interactive entities. Each event_handler in game_config maps a user action (click, hover, keypress) to a state transition: { from_panel, to_panel, entity_state_changes, transition }. Entity positions are set directly (not interpolated) when a panel transition occurs. The game_scene output does not use the reel render loop — it updates only on events. The compositor still applies at render time." ]

  node [ id 4  kind "OutputMode"  name "single_panel"
         description "One static SVG composition showing entities at their panel-final positions (t_ratio=1.0). No animation, no transitions, no event handlers."
         panel_layout_required false
         timeline_required false
         compositor_optional true
         note "The simplest output mode. Declares which panel_id to render and renders all entities at their t_ratio=1.0 keyframe positions. Used for stills, previews, and testing. The compositor can still apply a semantic tint." ]

  node [ id 5  kind "OutputMode"  name "storyboard"
         description "Sequential static panel sequence without animation. Each panel is rendered at its final entity positions. Used for pre-visualization, planning, and design review."
         panel_layout_required true
         timeline_required false
         compositor_optional false
         note "Same panel grid layout as animated_comic, but no CSS animation or SVG animate elements. Entities appear at their t_ratio=1.0 positions in each panel. Action annotations (the verb name and target entity) are rendered as small labels near the acting entity, using the action_timing data from scene_grammar. No compositor in storyboard mode — it would obscure the design review purpose." ]

  # ==========================================================
  # NODE TYPES — layout types
  # ==========================================================

  node [ id 10  kind "LayoutType"  name "horizontal_strip"
         description "Panels arranged in a horizontal row, equal width, left to right."
         note "For panel_count=3: panels are side by side. The canonical layout for a 3-panel comic strip. Panel width = (canvas_width - (panel_count+1) * gutter_px) / panel_count." ]

  node [ id 11  kind "LayoutType"  name "vertical_column"
         description "Panels stacked vertically, equal height, top to bottom."
         note "Panel height = (canvas_height - caption_total - (panel_count+1) * gutter_px) / panel_count." ]

  node [ id 12  kind "LayoutType"  name "grid"
         description "Panels in a 2D grid. Panel count must be a perfect square or declared with explicit rows/cols."
         note "For 4 panels: 2×2. For 6 panels: 2×3 or 3×2. rows × cols must equal panel_count." ]

  node [ id 13  kind "LayoutType"  name "splash"
         description "One large panel occupying most of the canvas. Typically used for a final or establishing panel. Companion panels are smaller."
         note "Panel count 2: splash (60% canvas width) + companion (40% minus gutter). Panel count 3: splash (50%) + 2 companions stacked vertically (25% each)." ]

  # ==========================================================
  # NODE TYPES — SVG container structure
  # ==========================================================

  node [ id 20  kind "SVGContainerSpec"  name "animated_comic_container"
         description "Declares the SVG element hierarchy for animated_comic output."

         root_element "svg"
         root_id "{output_id}"
         root_width "{canvas_width}"
         root_height "{canvas_height + caption_height_px * panel_count + gutter_px * 2}"
         root_attrs "xmlns='http://www.w3.org/2000/svg' overflow='hidden'"

         child_1 "defs"
         child_1_note "Contains: (1) clipPath per panel named '{output_id}-panel-{i}-clip'. Each clipPath has a rect matching panel x/y/width/height. (2) The compositor filter named '{output_id}-compositor' if compositor_ref is declared. (3) Any filter_def elements from asset-registry templates (e.g., the crystal glow filter)."

         child_2 "g id='{output_id}-background'"
         child_2_note "Single rect covering the full canvas. fill='#0d0f1a' (default dark background). No filter. No pointer-events."

         child_3 "g id='{output_id}-panel-container' filter='url(#{output_id}-compositor)'"
         child_3_note "Wraps all panels. The compositor filter is applied here. If no compositor_ref, omit the filter attribute. This group contains child groups for each panel: '{output_id}-panel-{i}'."

         panel_child "g id='{output_id}-panel-{i}'"
         panel_child_note "One per panel. Contains: (a) panel background rect (clipped), (b) '{output_id}-panel-{i}-entities' group (clipped, contains instantiated entity SVG elements from asset-registry templates), (c) panel border rect (NOT clipped — border sits on top)."

         caption_child "text id='{output_id}-panel-{i}-caption'"
         caption_child_note "Text element positioned below the panel rect. x = panel_x + panel_width/2, y = panel_y + panel_height + caption_height_px/2 + 4. text-anchor='middle'. fill='#c8d0e0'. font-size=13px. font-family='monospace'."

         note "The panel-container group receives the compositor filter. The semantic-overlay group in viewer/index.html uses a separate filter (#semantic-proj). These are independent and must not share a filter element."
  ]

  node [ id 21  kind "SVGContainerSpec"  name "reel_container"
         description "Declares the SVG element hierarchy for reel output."

         root_element "svg"
         root_id "{output_id}"
         root_width "{viewport_width}"
         root_height "{viewport_height + (controls ? 40 : 0)}"

         child_1 "defs"
         child_1_note "Compositor filter + template filter_defs. No clipPaths needed (single viewport, no panel clipping)."

         child_2 "g id='{output_id}-scene' filter='url(#{output_id}-compositor)'"
         child_2_note "The active scene viewport. At any moment, this group contains the entities for the current panel at their current interpolated positions. The render loop updates element attributes directly on the children of this group."

         child_3 "g id='{output_id}-transition-layer' opacity='0'"
         child_3_note "Used during panel transitions. APPLY_TRANSITION sets opacity to transition.to_panel_opacity and renders the incoming panel entities here. During a cut transition: this layer stays opacity=0 (the scene group swaps content instantly). During dissolve: this layer's opacity animates from 0 to 1 while the scene group animates from 1 to 0."

         child_4 "g id='{output_id}-controls'"
         child_4_note "Only present if reel_config.controls=true. Contains play/pause button and scrub bar SVG elements. Positioned at y=viewport_height + 4."
  ]

  node [ id 22  kind "SVGContainerSpec"  name "game_container"
         description "Declares the SVG element hierarchy for game_scene output."

         root_element "svg"
         root_id "{output_id}"
         root_width "{viewport_width}"
         root_height "{viewport_height}"
         root_attrs "tabindex='0'"
         root_note "tabindex='0' allows the SVG root to receive keyboard events."

         child_1 "defs"
         child_1_note "Compositor filter + template filter_defs. Per-entity hover highlight filter (optional)."

         child_2 "g id='{output_id}-scene' filter='url(#{output_id}-compositor)'"
         child_2_note "Active scene entities. Unlike reel, positions are set directly (not interpolated) on state transitions. The compositor still tints based on the semantic state at the time of the last user event."

         child_3 "g id='{output_id}-event-layer' pointer-events='all'"
         child_3_note "Transparent overlay group for hitbox elements. Contains rect elements (or polygon elements for shaped hitboxes) over interactive entities. Event listeners are attached to these hitbox elements, not to the visual entity elements. This ensures event handling is independent of the visual layer's fill/opacity."

         note "JavaScript event handlers from game_config.event_handlers are attached after the SVG is inserted into the DOM. Each handler: finds the from_panel entity positions, fires the state transition, updates entity positions, calls renderVectorBind to update compositor channels."
  ]

  # ==========================================================
  # NODE TYPES — computed layout for the robot scenario
  # ==========================================================

  node [ id 30  kind "LayoutInstance"  name "robot_scenario_comic"
         description "Computed panel layout for the 3-panel animated_comic output of robot_scenario_001."

         output_id "robot-comic"
         mode "animated_comic"
         layout_type "horizontal_strip"
         panel_count 3
         canvas_width 640
         canvas_height 300
         gutter_px 10
         caption_height_px 50
         border_width_px 2

         panel_width 193
         panel_height 230
         panel_note "panel_width = floor((640 - 4*10) / 3) = floor(600/3) = 200 — but with 2px border on each side: interior width = 196. Scene content renders at 640×360 scale and is clipped/scaled to fit 196×226 interior."

         panel_1_id "panel_1"
         panel_1_x 10  panel_1_y 10
         panel_1_caption "THE ROBOT ENTERS THE LABORATORY."

         panel_2_id "panel_2"
         panel_2_x 220  panel_2_y 10
         panel_2_caption "IT FINDS THE CRYSTAL."

         panel_3_id "panel_3"
         panel_3_x 430  panel_3_y 10
         panel_3_caption "THE LIGHTS TURN RED."

         scale_note "Scene coordinates are declared in a 640×360 reference frame. For comic panel output, the scene content is scaled by factor = 196/640 ≈ 0.306 and the vertical crop is centered. Each template's bbox (declared in asset-registry.gml) is used for positioning within the 640×360 frame, then scaled."
  ]

  # ==========================================================
  # CONSTRAINTS
  # ==========================================================

  constraint [
    name "scene_must_be_compiled_before_output"
    predicate "scene_declaration_status_compiled"
    arity 1
    scope "output_declaration"
    note "output_declaration.scene_ref must resolve to a scene_declaration with COMPILE_SCENE status=compiled. Output cannot be generated from a scene with status=declared (not yet compiled), status=gap (unresolved entities), or status=error. This prevents the renderer from encountering unresolved placeholders in the entity list."
    authority "declaration_only"
  ]

  constraint [
    name "compositor_filter_must_differ_from_semantic_proj"
    predicate "filter_id_ne_semantic-proj"
    arity 1
    scope "compositor_hook"
    note "compositor_hook.filter_id must not be 'semantic-proj'. The scene compositor and the phase navigator compositor are independent. They share channel input (the Sek 5-tuple) but must have distinct filter elements in the DOM. Sharing a filter would cause the scene content alpha to interact with the navigator overlay alpha, producing the same invisibility bug identified in vector-bind.gml."
    authority "declaration_only"
  ]

  constraint [
    name "compositor_preserves_element_alpha"
    predicate "feColorMatrix_a_row_is_identity"
    arity 1
    scope "compositor_hook"
    note "The scene compositor's feColorMatrix must have the A channel row as [0, 0, 0, 1, 0] (identity). Scene content elements (entity fills, background rects) are fully opaque by design. Modifying the A channel would make them partially transparent, breaking the layered SVG compositing. This is a different requirement from #semantic-proj, which intentionally modifies the A channel for the transparent overlay layer."
    authority "render_only"
  ]

  constraint [
    name "entity_identity_persists_across_output_modes"
    predicate "entity_id_stable_across_modes"
    arity 1
    scope "output_declaration"
    note "The entity_id declared in scene_grammar is the stable anchor for all output modes. The same entity_id maps to the same visual element in animated_comic, reel, game_scene, and single_panel. Switching output mode does not re-assign entity_ids, re-generate visual_specs, or change asset bindings. This is the output-layer expression of the entity_identity_persists_across_panels constraint from scene-grammar.gml."
    authority "declaration_only"
  ]

  constraint [
    name "game_event_handlers_reference_declared_panels"
    predicate "event_handler_panels_in_scene"
    arity 1
    scope "game_config"
    note "Every from_panel and to_panel in a game_config.event_handler must be a panel_id declared in the scene_declaration. Event handlers may not reference panels outside the scene. This prevents the game from transitioning to an undeclared (and therefore unrendered) panel state."
    authority "declaration_only"
  ]

  constraint [
    name "storyboard_has_no_compositor"
    predicate "storyboard_compositor_ref_absent"
    arity 1
    scope "output_declaration"
    note "output_declaration with mode=storyboard must not declare a compositor_ref. The storyboard is a design review tool — semantic tinting would obscure the visual design clarity that makes it useful. The constraint enforces the separation between design-review artifacts and semantic-augmented runtime artifacts."
    authority "declaration_only"
  ]

  constraint [
    name "gap_placeholder_always_visible"
    predicate "gap_placeholder_opacity_gt_zero"
    arity 1
    scope "comic_panel"
    note "Any entity_id whose visual_spec was resolved to 'template:gap-placeholder-v1' must be rendered with opacity=1.0 in all output modes. A gap placeholder must never be invisible — it communicates that an entity exists but has no resolved template. Making it invisible would create the false impression that the entity is absent from the scene. This applies in animated_comic, reel, game_scene, single_panel, and storyboard modes."
    authority "render_only"
  ]

  # ==========================================================
  # OPERATORS
  # ==========================================================

  operator [
    name "RENDER_PANEL"
    signature "scene_panel + visual_spec_map + comic_panel_layout → SVG_panel_group"
    authority "render_only"
    note "Instantiates the SVG group for one panel. Steps: 1) create <g id='{output_id}-panel-{i}'>, 2) append background rect with clip, 3) for each entity_id in scene_panel.entities_present: instantiate the entity SVG template at its declared position in the panel (from panel_positions in scene_grammar), apply any appearance_state overrides from asset-registry.gml, append to entity layer group, 4) append border rect (unclipped), 5) append caption text. Returns the complete <g> element for insertion into the DOM."
  ]

  operator [
    name "RENDER_REEL_FRAME"
    signature "timeline_declaration + t_ms → DOM_mutations"
    authority "render_only"
    note "Called every requestAnimationFrame tick. Steps: 1) determine current panel from t_ms vs. panel start/end times, 2) for each entity in current panel: call INTERPOLATE(entity_track, t_ms) to get current property values, 3) find the entity's SVG element in the DOM by entity_id, 4) update element attributes: transform for position, opacity, fill for appearance_state changes, 5) if in a panel transition: call APPLY_TRANSITION and update transition-layer, 6) call renderVectorBind to update compositor channels. The reel frame renderer mutates the DOM directly — it does not rebuild the SVG structure on each frame."
  ]

  operator [
    name "EMIT_GAME_STATE"
    signature "game_config + trigger_event → DOM_mutations + compositor_update"
    authority "render_only"
    note "Called when a game event fires. Steps: 1) find the matching event_handler for trigger_event from current panel, 2) apply entity_state_changes: for each change, update entity SVG element's appearance_state attributes, 3) execute the panel transition (cut or declared type), 4) call renderVectorBind to update compositor channels based on the new state. The compositor update on game events means that the semantic color tinting of the scene responds to player actions — the semantic channel values shift as the game state progresses."
  ]

  operator [
    name "APPLY_COMPOSITOR"
    signature "channel_values → feColorMatrix_values"
    authority "render_only"
    note "Computes the feColorMatrix values for the scene compositor from the Sek 5-tuple channel values. Input: { R: proposed, G: competing, B: context, A: delta } where values are 0.0 to 1.0 from renderVectorBind. Output: the 20-value feColorMatrix matrix string with A-row as identity: [ 1-G*0.2+R*0.3, 0, 0, 0, 0, | 0, 1-R*0.2+G*0.2, 0, 0, 0, | 0, 0, 1-R*0.2+B*0.3, 0, 0, | 0, 0, 0, 1, 0 ]. At low amplitude (all channels near 0): matrix is close to identity, scene renders in its declared colors. At high amplitude with strong proposed (high R): scene warms toward cyan/amber. At high G (strong competing): green channel elevated. At high B (strong context): blue channel elevated. The delta (A) does not modify the matrix — delta drives the ring and branch visualization in the phase navigator, not the scene content color."
  ]

  operator [
    name "EMIT_SCENE_OUTPUT"
    signature "output_declaration → SVG_root_element"
    authority "render_only"
    note "Top-level scene output operator. Dispatches to mode-specific rendering: animated_comic → RENDER_PANEL × panel_count + CSS animation injection; reel → SVGContainerSpec(reel_container) + reel loop initialization; game_scene → SVGContainerSpec(game_container) + event handler attachment; single_panel → RENDER_PANEL for the declared panel_id; storyboard → RENDER_PANEL × panel_count without animation. After generating the SVG structure, calls APPLY_COMPOSITOR to set the initial compositor state. Returns the complete SVG root element ready for DOM insertion."
  ]

  # ==========================================================
  # WORKED EXAMPLE — robot scenario output declarations
  # ==========================================================

  note "OUTPUT — animated_comic (primary mode for robot_scenario_001)"
  note "  output_id: 'robot-comic'"
  note "  mode: animated_comic"
  note "  scene_ref: robot_scenario_001"
  note "  timeline_ref: robot_scenario_timeline"
  note "  compositor_ref: robot-comic-compositor"
  note "  layout: horizontal_strip, 3 panels, 640×300 canvas"
  note ""
  note "  Panel positions (computed):"
  note "    panel_1: x=10, y=10, w=193, h=230, caption='THE ROBOT ENTERS THE LABORATORY.'"
  note "    panel_2: x=220, y=10, w=193, h=230, caption='IT FINDS THE CRYSTAL.'"
  note "    panel_3: x=430, y=10, w=193, h=230, caption='THE LIGHTS TURN RED.'"
  note ""
  note "  Compositor:"
  note "    filter_id: 'robot-comic-compositor'"
  note "    target_layer: 'robot-comic-panel-container'"
  note "    channel_source: sek_5tuple"
  note "    matrix_formula: channel_tint_preserve_alpha"
  note "    authority: render_only"
  note ""
  note "  Initial compositor state (before any semantic events):"
  note "    R=0, G=0, B=0, A=0 → feColorMatrix ≈ identity → scene renders in declared template colors"
  note "  After BASEBALL-µ activates (high R, some G):"
  note "    R=0.6, G=0.2, B=0.1 → warm tint; mechanism-dominant colors (cyan/amber shift)"
  note "  After JOKE-µ activates (high G, B keyed out):"
  note "    R=0.2, G=0.5, B=0 (B keyed by JOKE key_out) → competing paths green-tinted"
  note ""
  note "OUTPUT — reel (cinematic mode for robot_scenario_001)"
  note "  output_id: 'robot-reel'"
  note "  mode: reel"
  note "  fps: 24"
  note "  loop: false"
  note "  viewport: 640×360"
  note "  total_duration_ms: 7300 (from timeline_grammar worked example)"
  note ""
  note "OUTPUT — game_scene (interactive mode for robot_scenario_001)"
  note "  output_id: 'robot-game'"
  note "  mode: game_scene"
  note "  initial_panel: panel_1"
  note "  event_handlers:"
  note "    { trigger: 'player_advance', from_panel: panel_1, to_panel: panel_2,"
  note "      entity_state_changes: [],"
  note "      transition: { type: 'dissolve', duration_ms: 300 } }"
  note "    { trigger: 'player_activate', from_panel: panel_2, to_panel: panel_3,"
  note "      entity_state_changes: ["
  note "        { entity_id: crystal_001, appearance_state: activated },"
  note "        { entity_id: robot_001, appearance_state: activated },"
  note "        { entity_id: laboratory_001, appearance_state: red }"
  note "      ],"
  note "      transition: { type: 'cut', duration_ms: 0 } }"
  note "  win_condition: { type: panel_reached, panel_id: panel_3 }"
  note ""
  note "COMPOSITOR NOTE: The scene compositor (#robot-comic-compositor, #robot-reel-compositor,"
  note "  #robot-game-compositor) is a SEPARATE filter from the phase navigator compositor"
  note "  (#semantic-proj in viewer/index.html). They are related architecturally (both pull from"
  note "  the Sek 5-tuple) but are independent DOM elements on independent SVG layers."
  note "  The phase navigator shows WHERE in semantic space the conversation is."
  note "  The scene output shows WHAT is generated from that semantic position."
  note "  Both receive the same channel values. Neither modifies the other's filter element."
]
