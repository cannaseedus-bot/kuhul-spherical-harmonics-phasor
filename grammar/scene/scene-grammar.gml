graph [
  schema "gml-registry/1"
  graph_id "registry/gml-scene-grammar"
  extension [ schema_id "kuhul.scene.grammar/1" owner "kuhul.scene" ]

  resolver [ scheme "kuhul" kind "node_addressable" ]
  resolver [ scheme "gml"   kind "whole_graph" ]

  requires [ schema_id "kuhul.semantic.chat-dag/1"
             reason "DAG node types are the semantic source of scene entity declarations" ]
  requires [ schema_id "kuhul.viewer.vector-bind/1"
             reason "vector-bind is the compositor layer downstream of scene assembly" ]
  requires [ schema_id "kuhul.semantic.cfpc-gate/1"
             reason "question_only authority model; image_generation_only gate extends the same pattern" ]

  # Pipeline position:
  # KUHUL Semantic Cycle → DAG / 5-Basis State → SCENE GRAMMAR (this contract)
  #   → Visual Grammar → Scene Assembly → Vector-bind / Compositor → SVG / Comic / Reel / Game
  #
  # This contract covers the first step: converting accumulated DAG state into a typed
  # scene_declaration with entities, environment, actions, relationships, panels, and
  # generation requests. It does NOT cover asset generation, scene assembly, or rendering.
  # Those are downstream contracts: visual-grammar.gml, asset-registry.gml,
  # timeline-grammar.gml, scene-output.gml.
  #
  # Critical distinction: this contract generates SCENE INSTRUCTIONS, not visual effects.
  # feColorMatrix transforms colors. scene-grammar.gml declares what must be drawn,
  # who is in the scene, what they do, and how the scene changes. Visual grammar resolves
  # those declarations to drawable specifications. The scene grammar is the bridge between
  # semantic meaning and visual production.

  # ==========================================================
  # CONTRACTS
  # ==========================================================

  contract [ name "scene_declaration"
             required "id" required "mode" required "entities" required "environment"
             required "actions" required "panels" ]

  contract [ name "scene_entity"
             required "entity_id" required "class" required "appearance"
             required "persistent_identity" required "generation" ]

  contract [ name "scene_environment"
             required "id" required "type" required "lighting" ]

  contract [ name "scene_action"
             required "id" required "actor" required "verb" required "duration" ]

  contract [ name "scene_panel"
             required "id" required "action" required "duration" ]

  contract [ name "scene_relationship"
             required "subject" required "predicate" required "object" ]

  contract [ name "generation_request"
             required "mode" required "authority" ]

  # ==========================================================
  # FIELDS — scene_declaration
  # ==========================================================

  field [ name "id"       type "string"  applies_to "scene_declaration"
          note "Stable semantic identifier for this scene. Survives across output modes (comic, reel, game). Never reused within a session." ]

  field [ name "mode"     type "enum"    applies_to "scene_declaration"
          values "animated_comic" "reel" "game_scene" "single_panel" "storyboard"
          note "Declares the output target. The same scene specification compiles into any declared mode — same scene graph, different output pipeline. The scene grammar is mode-agnostic; the scene-output.gml contract handles per-mode rendering." ]

  field [ name "entities"    type "array"  applies_to "scene_declaration"
          note "Ordered list of scene_entity declarations. Order determines default z-layer (first=background, last=foreground) unless overridden by entity.spatial_layer. Only declared entities may appear in panels." ]

  field [ name "environment" type "ref:SceneEnvironment"  applies_to "scene_declaration"
          note "Reference to the scene_environment declaration. Must be resolved before entities can be spatially positioned. An unresolved environment blocks scene assembly." ]

  field [ name "actions"     type "array"  applies_to "scene_declaration"
          note "Sequence of scene_action declarations. Order declares the narrative sequence. Actions reference declared entities by entity_id — no undeclared actors or targets." ]

  field [ name "panels"      type "array"  applies_to "scene_declaration"
          note "Composition units: comic panels, storyboard frames, animation beats. Each panel references actions and entities from this scene_declaration. Panel count is not fixed by this contract — it is determined by the narrative structure." ]

  field [ name "source_dag"  type "string" applies_to "scene_declaration"
          note "Reference to the DAG session that produced this scene. The DAG's accumulated nodes and edges are the semantic provenance. Used for session replay and scene coherence verification." ]

  # ==========================================================
  # FIELDS — scene_entity
  # ==========================================================

  field [ name "entity_id"           type "string"  applies_to "scene_entity"
          note "Stable semantic identity. IMMUTABLE across all panels, scenes, and output modes. entity_id is not a visual asset id — it is the semantic anchor. robot_001 in panel_1 and robot_001 in panel_4 are the same entity. Any two scene_entity records sharing an entity_id must have the same class, subclass, and persistent_identity value." ]

  field [ name "class"               type "enum"    applies_to "scene_entity"
          values "character" "object" "environment_element" "effect" "structural"
          note "Semantic class determines which generation templates are available and which authority gate is required. class is set at entity declaration and does not change across panels." ]

  field [ name "subclass"            type "string"  applies_to "scene_entity"
          note "Refinement within class: character.robot, character.human, object.artifact, object.tool, effect.light_change, effect.particle. Used to select the specific procedural template or model prompt. Declared in dot notation: class.subclass." ]

  field [ name "appearance"          type "string"  applies_to "scene_entity"
          note "Natural-language appearance description. This is the semantic appearance spec — not a pixel description. 'mechanical_humanoid', 'glowing_crystal', 'standard_laboratory_lighting_rig'. The visual grammar layer resolves this to a drawable specification. Appearance may change state across panels (e.g., crystal before/after activation), but entity_id stays constant." ]

  field [ name "appearance_state"    type "string"  applies_to "scene_entity"
          note "Current appearance state modifier. 'default', 'activated', 'damaged', 'held'. Used when an entity's appearance changes state without changing its identity. 'crystal_001 appearance_state=activated' has the same entity_id as 'crystal_001 appearance_state=default' but a different asset_ref." ]

  field [ name "persistent_identity" type "boolean" applies_to "scene_entity"
          default true
          note "When true: the entity_id → asset_ref binding is locked after first successful generation. All subsequent panels must reuse the same visual asset for the same appearance_state. This is non-negotiable for coherent comics, animation, and games. The robot in panel_4 must look like the robot in panel_1." ]

  field [ name "spatial_layer"       type "enum"    applies_to "scene_entity"
          values "background" "midground" "foreground" "overlay" "ui"
          note "Declares the entity's layer in the scene composition. background renders first (drawn first, furthest from camera), foreground renders last (drawn on top, closest to camera). Standard SVG painter order. Environment elements default to background; characters to foreground." ]

  field [ name "generation"          type "ref:generation_request" applies_to "scene_entity"
          note "How to produce the visual asset for this entity. Either procedural or model_request. Both modes consume the same entity declaration — they differ only in how the asset is produced. See generation_request contract." ]

  # ==========================================================
  # FIELDS — scene_environment
  # ==========================================================

  field [ name "id"             type "string"  applies_to "scene_environment"
          note "Stable environment id. 'laboratory_001' persists across all panels that share this environment. If a scene moves to a new location, declare a new scene_environment." ]

  field [ name "type"           type "enum"    applies_to "scene_environment"
          values "laboratory" "forest" "city_interior" "alien_structure" "void" "domestic" "vehicle" "abstract"
          note "Environment type selects the base template (procedural) or scene description (model_request)." ]

  field [ name "lighting"       type "object"  applies_to "scene_environment"
          note "Lighting state declaration: { initial: 'standard', transitions: [{ at_action: 'action_id', to: 'state', duration_ms: N }] }. Lighting is an environment property, not a panel property — it persists until a declared transition changes it. A lighting condition that persists after an event is a state transition; one that returns to baseline is an effect entity." ]

  field [ name "atmosphere"     type "string"  applies_to "scene_environment"
          note "Semantic atmosphere description: 'clinical and sterile', 'ancient and overgrown', 'tense and pressurized'. Not a pixel specification — the visual grammar resolves this to environmental adjustments (color temperature, particle density, overlay opacity)." ]

  field [ name "spatial_bounds" type "object"  applies_to "scene_environment"
          note "Declared spatial extent: { width, height, depth }. Used for entity positioning and camera framing. 'depth' is semantic (foreground/background distance), not literal meters. width and height are relative units for the compositor." ]

  # ==========================================================
  # FIELDS — scene_action
  # ==========================================================

  field [ name "id"       type "string"      applies_to "scene_action" ]

  field [ name "actor"    type "entity_id_ref" applies_to "scene_action"
          note "entity_id of the acting entity. Must appear in scene_declaration.entities. For environment-driven actions (e.g. lights change without an actor), actor may be null." ]

  field [ name "verb"     type "ref:ActionVerb" applies_to "scene_action"
          note "Semantic action verb. Declares WHAT happens, not how to animate it. The timeline grammar resolves verb → animation instruction sequence. Verbs not in the ActionVerb registry are classified 'narrative' (not animatable by default)." ]

  field [ name "target"   type "entity_id_ref" applies_to "scene_action"
          note "Optional: entity_id of the target entity or environment element. 'robot_001 picks_up crystal_001' → actor=robot_001, verb=pick_up, target=crystal_001." ]

  field [ name "duration" type "integer"     applies_to "scene_action"
          note "Duration in milliseconds. Minimum meaningful unit: 300ms. 0 = instantaneous (cut). Used by the timeline grammar for frame allocation and transition scheduling." ]

  field [ name "effects"  type "array"       applies_to "scene_action"
          note "Side effects of this action on the scene state. Each effect is a declared state transition: { target_entity_id, property, from_value, to_value, duration_ms }. Effects are applied by the scene assembly layer after the action completes." ]

  # ==========================================================
  # FIELDS — scene_panel
  # ==========================================================

  field [ name "id"               type "string"       applies_to "scene_panel" ]

  field [ name "action"           type "action_id_ref" applies_to "scene_panel"
          note "The action id this panel captures. The panel is a visual snapshot of this action's state at the moment of peak visual interest (determined by the timeline grammar, not this contract)." ]

  field [ name "entities_present" type "array"        applies_to "scene_panel"
          note "entity_ids visible in this panel. Subset of scene_declaration.entities. Only declared entities may appear. Order within this array does not override entity.spatial_layer." ]

  field [ name "camera"           type "enum"         applies_to "scene_panel"
          values "wide" "medium" "close_up" "extreme_close_up" "over_shoulder" "bird_eye" "low_angle"
          note "Camera framing for this panel. The scene assembly layer uses this to crop, scale, and position the scene graph output for the compositor." ]

  field [ name "duration"         type "integer"      applies_to "scene_panel"
          note "Panel display duration in ms. Used for reel/animation output modes. For comic mode, duration is display-time recommendation only." ]

  field [ name "caption"          type "string"       applies_to "scene_panel"
          note "Optional narrative caption for comic mode. Not an animation instruction. The caption is semantic narration; it may be suppressed in non-comic output modes." ]

  # ==========================================================
  # FIELDS — scene_relationship
  # ==========================================================

  field [ name "subject"    type "entity_id_ref"       applies_to "scene_relationship" ]
  field [ name "predicate"  type "ref:RelationshipType" applies_to "scene_relationship" ]
  field [ name "object"     type "entity_id_ref"        applies_to "scene_relationship" ]

  field [ name "qualifier"  type "string" applies_to "scene_relationship"
          note "Spatial or temporal qualifier: 'foreground', 'approaching', 'above', 'immediately_before'. Used by scene assembly for precise entity positioning and narrative ordering." ]

  field [ name "panel_scope" type "array" applies_to "scene_relationship"
          note "Optional: list of panel_ids where this relationship holds. If absent, the relationship holds for the entire scene. If present, it activates only in the named panels (e.g., 'holds' relationship for robot_001→crystal_001 activates only in panels 2 and 3)." ]

  # ==========================================================
  # FIELDS — generation_request
  # ==========================================================

  field [ name "mode"      type "enum"    applies_to "generation_request"
          values "procedural" "model_request"
          note "procedural: entity class → known SVG path/sprite template → instantiate with appearance params. Deterministic, no external call, requires a declared template for the entity subclass in asset-registry.gml. model_request: entity class + appearance → prompt → invoke image_generation_only gate. Non-deterministic, requires explicit gate authorization. Both modes consume the same scene_entity declaration." ]

  field [ name "authority" type "enum"    applies_to "generation_request"
          values "image_generation_only" "composition_only" "render_only"
          note "Authority gate required for this generation step. image_generation_only: authorize visual asset synthesis. composition_only: assemble already-authorized assets. render_only: display an approved scene spec. These gates are non-transitive: authorizing image_generation_only does not authorize composition_only or render_only." ]

  field [ name "asset_ref" type "string"  applies_to "generation_request"
          note "Stable visual asset identifier linked to this entity_id + appearance_state. When persistent_identity=true, this ref is locked after first successful generation — all subsequent panels use this ref unchanged. If asset_ref is null, generation has not yet been fulfilled." ]

  field [ name "template"  type "string"  applies_to "generation_request"
          note "Required for mode=procedural: the template id in asset-registry.gml. If the template does not exist for this entity subclass, procedural generation is unavailable. The correct response is to declare a gap (not to invent a template) or fall back to mode=model_request." ]

  field [ name "prompt"    type "string"  applies_to "generation_request"
          note "Required for mode=model_request: the semantic prompt sent to the image model. Derived from entity.appearance + environment.type + scene.context. Must not include KUHUL internal state, DAG weights, or session history. Prompt construction is a declared operation — not implicit from the entity declaration alone." ]

  field [ name "status"    type "enum"    applies_to "generation_request"
          values "declared" "requested" "fulfilled" "failed"
          default "declared"
          note "declared: generation is specified but not yet authorized or executed. requested: gate has been invoked, awaiting result. fulfilled: asset_ref is populated with a valid asset. failed: generation returned no usable asset — treat as a gap, invoke question_only gate to clarify the visual specification. A 'declared' request is not an authorization to generate." ]

  # ==========================================================
  # NODE TYPES — entity classes
  # ==========================================================

  node [ id 1  kind "EntityClass"  name "character"
         description "An agent that acts in the scene."
         subclasses "character.robot" "character.human" "character.creature" "character.humanoid_alien" "character.non_humanoid_alien"
         generation_modes "procedural" "model_request"
         persistent_identity_required true
         note "Characters are the primary narrative actors. Their identity must be consistent across all panels they appear in. A character who looks different between panels is a coherence violation." ]

  node [ id 2  kind "EntityClass"  name "object"
         description "A non-agent physical item that can participate in actions as a target or instrument."
         subclasses "object.artifact" "object.tool" "object.container" "object.structural" "object.furniture"
         generation_modes "procedural" "model_request"
         persistent_identity_required true
         note "Objects that are picked up, activated, or transformed must maintain identity across those state changes. The crystal before activation and after activation is the same entity with a different appearance_state." ]

  node [ id 3  kind "EntityClass"  name "environment_element"
         description "Part of the environment that is distinct enough to be referenced by actions."
         subclasses "environment_element.door" "environment_element.console" "environment_element.lighting_rig" "environment_element.window" "environment_element.floor"
         generation_modes "procedural" "model_request"
         persistent_identity_required false
         note "Distinguished from the whole environment by being actionable: a door can be opened, a console can be activated. The environment is a background; environment_elements participate in the foreground action." ]

  node [ id 4  kind "EntityClass"  name "effect"
         description "A visual effect that is not a physical entity. Transient by definition."
         subclasses "effect.light_change" "effect.particle_burst" "effect.screen_flash" "effect.overlay" "effect.environmental_shift"
         generation_modes "procedural"
         persistent_identity_required false
         note "Effects do not require persistent_identity. Exception: a lighting state that persists across panels is an environment.lighting.transition, not an effect entity. The distinction is persistence — if the scene is different after the effect ends, it was a state transition." ]

  node [ id 5  kind "EntityClass"  name "structural"
         description "Architectural or geographic features that participate in actions."
         subclasses "structural.wall" "structural.column" "structural.corridor" "structural.terrain" "structural.platform"
         generation_modes "procedural" "model_request"
         persistent_identity_required false ]

  # ==========================================================
  # NODE TYPES — environment types
  # ==========================================================

  node [ id 10  kind "EnvironmentType"  name "laboratory"
         subtype "scientific"
         lighting_default "standard"
         atmosphere_default "clinical and sterile"
         generation_modes "procedural" "model_request"
         note "Laboratory environments support lighting state transitions (standard → emergency_red, standard → dim, etc.) as declared in scene_environment.lighting.transitions." ]

  node [ id 11  kind "EnvironmentType"  name "alien_structure"
         subtype "extraterrestrial"
         lighting_default "bioluminescent"
         atmosphere_default "ancient and unknown"
         generation_modes "model_request"
         note "Alien structures have no declared procedural template. mode=model_request is required. This is not a capability claim — the gate must be implemented before this environment type can be generated." ]

  node [ id 12  kind "EnvironmentType"  name "void"
         subtype "abstract"
         lighting_default "none"
         atmosphere_default "null"
         generation_modes "procedural"
         note "Void is the default environment when no environment is declared. No background, no lighting. Used for entity isolation or abstract scenes. Procedural void is a blank SVG surface — no template required." ]

  node [ id 13  kind "EnvironmentType"  name "forest" ]
  node [ id 14  kind "EnvironmentType"  name "city_interior" ]
  node [ id 15  kind "EnvironmentType"  name "domestic" ]
  node [ id 16  kind "EnvironmentType"  name "vehicle" ]
  node [ id 17  kind "EnvironmentType"  name "abstract"
         note "Semantic/conceptual environments that have no literal spatial interpretation. Used for dream sequences, memory visualizations, or metaphorical scenes." ]

  # ==========================================================
  # NODE TYPES — action verbs
  # ==========================================================

  node [ id 20  kind "ActionVerb"  name "enter"
         semantic "actor moves from outside to inside a spatial boundary"
         spatial_effect "actor position transitions from exterior to interior of target environment or structure"
         relationship_created "contains(environment, actor)"
         animation_hint "approach → threshold_crossing → interior_establish"
         duration_typical_ms 2000 ]

  node [ id 21  kind "ActionVerb"  name "pick_up"
         semantic "actor grasps and lifts target object from its resting position"
         spatial_effect "target object becomes spatially attached to actor's manipulator"
         relationship_created "holds(actor, target)"
         animation_hint "reach → grasp → lift"
         duration_typical_ms 1500 ]

  node [ id 22  kind "ActionVerb"  name "activate"
         semantic "actor initiates the target entity's declared function"
         spatial_effect "target entity's appearance_state changes; declared effects in action.effects fire"
         relationship_created "activates(actor, target)" "causes(target, effect)"
         animation_hint "contact → state_change → effect_propagation"
         duration_typical_ms 800 ]

  node [ id 23  kind "ActionVerb"  name "observe"
         semantic "actor directs sustained attention toward target — a reactive, not productive, action"
         spatial_effect "none — purely narrative/reactive"
         relationship_created "faces(actor, target)"
         animation_hint "orientation_change → reaction_expression"
         duration_typical_ms 1000 ]

  node [ id 24  kind "ActionVerb"  name "exit"
         semantic "actor moves from inside to outside a spatial boundary"
         spatial_effect "actor position transitions from interior to exterior"
         relationship_removed "contains(environment, actor)"
         duration_typical_ms 1500 ]

  node [ id 25  kind "ActionVerb"  name "transform"
         semantic "target entity changes its appearance_state or class without actor physical interaction"
         spatial_effect "target.appearance_state changes; asset_ref may update if appearance_state has a declared visual variant"
         note "Used for environment-driven state changes: lighting_change, ambient_shift. Actor may be null for environment-driven transformations." ]

  node [ id 26  kind "ActionVerb"  name "move_to"
         semantic "actor changes its spatial position within the scene to approach a declared target location"
         spatial_effect "actor spatial_position updates; spatial relationships adjust"
         duration_typical_ms 1800 ]

  node [ id 27  kind "ActionVerb"  name "place"
         semantic "actor sets target object down at a declared location"
         spatial_effect "target object detaches from actor; rests at declared position"
         relationship_removed "holds(actor, target)"
         duration_typical_ms 1000 ]

  # ==========================================================
  # NODE TYPES — authority gates
  # ==========================================================

  node [ id 30  kind "AuthorityGate"  name "question_only"
         inherited_from "kuhul.semantic.cfpc-gate/1"
         scope "semantic"
         permitted_ops "propose_clarifying_question"
         forbidden_ops "generate_visual_asset" "modify_scene_graph" "invoke_model" "modify_entity_identity"
         status "implemented"
         note "Existing gate. Requests missing semantic information from Gemma3:17882. The question_only gate is for semantic gaps — missing entity descriptions, unclear actions, ambiguous environments. It does NOT authorize visual generation." ]

  node [ id 31  kind "AuthorityGate"  name "image_generation_only"
         scope "visual_asset"
         permitted_ops "generate_visual_asset_for_declared_entity"
         forbidden_ops "modify_scene_graph" "access_session_history" "modify_entity_identity" "execute_scene" "compose_panels" "render_output"
         status "declared"
         note "New gate. Authorizes generation of one visual asset for one generation_request. Scoped: image_generation_only does not authorize composition or rendering. Declared here; invocation requires explicit authorization AND a connected image model endpoint. Status=declared means the gate contract exists; the gate is not yet wired to an image model." ]

  node [ id 32  kind "AuthorityGate"  name "composition_only"
         scope "scene_assembly"
         permitted_ops "position_entities" "layer_assets" "apply_camera_framing" "compose_panels" "apply_spatial_relationships"
         forbidden_ops "generate_new_assets" "invoke_model" "modify_entity_identity" "render_output"
         status "declared"
         note "Assembles already-authorized and fulfilled assets into a scene layout. May not invoke image_generation_only. The separation ensures the composition layer cannot silently generate new visual content while compositing." ]

  node [ id 33  kind "AuthorityGate"  name "render_only"
         scope "display"
         permitted_ops "render_svg" "render_canvas" "emit_panel_sequence" "emit_animation_frames" "emit_game_state"
         forbidden_ops "generate_new_assets" "invoke_model" "modify_scene_graph" "modify_entity_identity" "compose_panels"
         status "declared"
         note "Renders an approved, composed scene to the output surface. May not modify the scene graph. By the time render_only fires, all entities must have fulfilled asset_refs. render_only is the final step in the pipeline." ]

  # ==========================================================
  # NODE TYPES — relationship types
  # ==========================================================

  node [ id 40  kind "RelationshipType"  name "contains"
         spatial true  temporal false
         note "Subject's spatial boundary encloses object. 'laboratory_001 contains robot_001'. Created when actor completes enter verb. Removed when actor completes exit verb." ]

  node [ id 41  kind "RelationshipType"  name "approaches"
         spatial true  temporal true
         note "Subject is moving toward object's spatial boundary. Used in enter actions before threshold crossing. Transient: replaced by contains once the threshold is crossed." ]

  node [ id 42  kind "RelationshipType"  name "holds"
         spatial true  temporal false
         note "Subject has established physical contact with and is supporting object. Created by pick_up, removed by place or drop." ]

  node [ id 43  kind "RelationshipType"  name "activates"
         spatial false  temporal true
         note "Subject has initiated object's declared function. Created by activate verb. Triggers declared effects in scene_action.effects." ]

  node [ id 44  kind "RelationshipType"  name "faces"
         spatial true  temporal false
         note "Subject's facing direction is oriented toward object. Used for camera over_shoulder framing and reaction shots." ]

  node [ id 45  kind "RelationshipType"  name "causes"
         spatial false  temporal true
         note "Subject's action is the declared cause of object's state change. The activated crystal causes the lighting_change. Causal chains are traceable: causes edges form the event graph the timeline grammar sequences." ]

  node [ id 46  kind "RelationshipType"  name "positioned_at"
         spatial true  temporal false
         note "Subject occupies a declared spatial position relative to the scene or another entity: { x_relative, y_relative, spatial_layer }. Used for precise panel composition when the default spatial_layer ordering is insufficient." ]

  # ==========================================================
  # CONSTRAINTS
  # ==========================================================

  constraint [
    name "entity_identity_persists_across_panels"
    predicate "entity_id_immutable"
    arity 1
    scope "scene_entity"
    note "entity_id is a stable semantic anchor. It must be identical across every panel, scene, and output mode where this entity appears. robot_001 in panel_1 and robot_001 in panel_4 are the same entity — same class, same subclass, same persistent_identity, same asset_ref per appearance_state. Visual representation may vary by output mode and appearance_state; semantic identity is non-negotiable. Without this constraint, there is no coherent comic, animation, or game — the robot changes face between panels."
    authority "declaration_only"
  ]

  constraint [
    name "scene_declares_before_generation"
    predicate "generation_status_bounded"
    arity 1
    scope "generation_request"
    note "A generation_request with status=declared is a specification, not an authorization to generate. The generation gate (image_generation_only or composition_only) must be explicitly invoked before status transitions to 'requested'. A declared request does not authorize execution. Same discipline as model-edit proposals in the CI-CL pipeline."
    authority "declaration_only"
  ]

  constraint [
    name "procedural_requires_declared_template"
    predicate "template_ref_exists"
    arity 1
    scope "generation_request"
    note "mode=procedural requires a template field referencing a declared template in asset-registry.gml. If no template exists for the entity subclass, procedural generation is NOT available. The correct response is to declare a generation gap and either (a) write the template, (b) fall back to mode=model_request with explicit gate authorization, or (c) invoke question_only to get more appearance specification. Claiming procedural generation without a known template is a contract violation."
    authority "declaration_only"
  ]

  constraint [
    name "model_request_requires_explicit_gate"
    predicate "authority_gate_declared"
    arity 1
    scope "generation_request"
    note "mode=model_request requires authority=image_generation_only. The gate must be explicitly invoked — it is not activated by the generation_request declaration alone. No implicit model invocation. The gate must be both declared (this contract) and implemented (a connected image model endpoint) before model_request generation is available."
    authority "declaration_only"
  ]

  constraint [
    name "both_generation_routes_consume_same_spec"
    predicate "scene_entity_is_route_independent"
    arity 2
    scope "generation_request"
    note "Both procedural and model_request consume the same scene_entity declaration (entity_id, class, subclass, appearance, appearance_state, spatial_layer). The generation.mode field is the ONLY difference. A scene_entity may switch from procedural to model_request (or back) without changing its semantic identity. The two routes are implementations of the same spec, not different specs. This constraint is what allows the same scene_declaration to compile differently when procedural templates become available."
    authority "declaration_only"
  ]

  constraint [
    name "environment_resolves_before_entity_positioning"
    predicate "dependency_order"
    arity 1
    scope "scene_declaration"
    note "The environment declaration must be resolved (all required fields populated, type must be a declared EnvironmentType) before entities can be spatially positioned within it. An entity with spatial_layer=foreground in an unresolved environment has no reference frame. The scene composition layer blocks entity positioning until environment status is at least 'declared'."
    authority "declaration_only"
  ]

  constraint [
    name "all_panel_entities_must_be_scene_declared"
    predicate "entity_ref_exists_in_scene"
    arity 1
    scope "scene_panel"
    note "Every entity_id in a panel's entities_present must appear in the parent scene_declaration.entities array. No undeclared entities may appear in a panel. Entities cannot materialize in a panel without being semantically established in the scene_declaration. This is the scene coherence boundary."
    authority "declaration_only"
  ]

  constraint [
    name "lighting_state_is_environment_property"
    predicate "effect_classification"
    arity 1
    scope "scene_environment"
    note "A lighting condition that persists across panels after an event is an environment.lighting.transitions entry, not an effect entity. A one-shot flash is an effect entity (class=effect, subclass=effect.screen_flash). The distinction: if the scene is permanently different after the event, it was a state transition; if the scene returns to its previous appearance, it was an effect. 'Lights turn red' in the robot scenario = persistent state transition → environment.lighting.transitions. A camera flash = effect entity."
    authority "declaration_only"
  ]

  constraint [
    name "image_generation_only_does_not_imply_composition"
    predicate "gate_authority_non_transitive"
    arity 1
    scope "generation_request"
    note "Invoking the image_generation_only gate authorizes generation of one visual asset for one entity. It does NOT authorize: assembling that asset into a scene, positioning it relative to other entities, or rendering the composed scene. Those require composition_only and render_only gates respectively. The four authority gates are non-transitive. Authorizing a downstream step does not authorize upstream steps, and authorizing image_generation_only does not propagate forward to composition or render."
    authority "declaration_only"
  ]

  constraint [
    name "scene_identity_does_not_require_visual_identity"
    predicate "semantic_visual_separation"
    arity 1
    scope "scene_entity"
    note "entity_id is the semantic identity. asset_ref is the visual identity. They are linked but separate. The same semantic entity may have different asset_refs in different output modes (procedural SVG asset_ref in comic mode, generated PNG asset_ref in reel mode), as long as both are consistent within their output mode and both link to the same entity_id. Semantic identity is non-negotiable; visual representation is output-mode-dependent."
    authority "declaration_only"
  ]

  constraint [
    name "action_actors_and_targets_must_be_declared"
    predicate "entity_ref_exists_in_scene"
    arity 1
    scope "scene_action"
    note "Every scene_action.actor and scene_action.target must reference an entity_id declared in scene_declaration.entities. The only exception: actor=null for environment-driven transformations (transform verb with no initiating agent). No undeclared actors. No undeclared targets."
    authority "declaration_only"
  ]

  # ==========================================================
  # OPERATORS
  # ==========================================================

  operator [
    name "RESOLVE_ENTITY"
    signature "DAG_node → scene_entity"
    authority "declaration_only"
    note "Maps a DAG claim or evidence node to a scene_entity declaration. DAG node types: claim/unverified → generation.status=declared; evidence/observed → generation.status=requested or fulfilled. The DAG value field becomes the entity appearance description. The entity class is inferred from the value's semantic field (character, object, etc.). RESOLVE_ENTITY fires at Pop phase."
  ]

  operator [
    name "RESOLVE_ENVIRONMENT"
    signature "DAG_anchor → scene_environment"
    authority "declaration_only"
    note "Maps a DAG anchor node (ground state) to a scene_environment declaration. Anchor nodes represent established context — the laboratory is a ground state once the user establishes it. RESOLVE_ENVIRONMENT fires at Wo phase when a DAG anchor node's value matches a declared EnvironmentType."
  ]

  operator [
    name "RESOLVE_ACTION"
    signature "DAG_edge → scene_action"
    authority "declaration_only"
    note "Maps a DAG edge to a scene_action declaration. The edge's from/to nodes become the action's actor/target. The edge's relation maps to an ActionVerb: 'supports' → narrative (not animatable), 'activates' → ActionVerb.activate, 'causes' → ActionVerb.transform. DAG edges without a matching ActionVerb are marked 'narrative' in the scene_action but do not generate animation instructions. RESOLVE_ACTION fires at Yax phase."
  ]

  operator [
    name "REQUEST_GENERATION"
    signature "scene_entity → generation_request"
    authority "image_generation_only"
    note "Assembles the generation_request payload from the scene_entity declaration. For procedural: looks up the template in asset-registry.gml by entity.subclass. For model_request: constructs the prompt from entity.appearance + environment.type + scene context (not session history, not DAG weights). Returns a generation_request with status=requested. Does NOT invoke the image model — gate invocation is a separate authorized step. REQUEST_GENERATION fires at Ch'en phase for entities with status=declared."
  ]

  operator [
    name "COMPILE_SCENE"
    signature "scene_declaration → panel_sequence"
    authority "composition_only"
    note "Compiles all resolved entities and actions into an ordered panel sequence. Applies camera framing, z-ordering by spatial_layer, and spatial relationships. Applies environment lighting state at each panel's action timestamp. Output is a panel_sequence that the render layer can emit as SVG, comic, reel, or game scene. COMPILE_SCENE does not invoke any generation gate — all entities must have asset_ref populated before this operator runs. Fires at Xul phase."
  ]

  operator [
    name "EMIT_SCENE"
    signature "panel_sequence → output"
    authority "render_only"
    note "Renders the composed panel_sequence to the declared output mode: animated_comic → SVG panels with captions; reel → timed SVG/canvas frame sequence; game_scene → interactive state graph with declared entity positions; single_panel → one SVG composition. EMIT_SCENE hands off to vector-bind.gml for the final compositor step. Fires at Xul phase, downstream of COMPILE_SCENE."
  ]

  # ==========================================================
  # PHASE CORRESPONDENCE — KUHUL phases as scene grammar stages
  # ==========================================================

  note "Pop (detect): RESOLVE_ENTITY fires. DAG claim nodes accumulate as scene_entity declarations. Each detected noun in the input becomes a candidate scene entity — class and subclass inferred from the semantic field. Entities are unresolved at Pop; they have class and appearance but no asset_ref."
  note "Wo (bind): RESOLVE_ENVIRONMENT fires. The environment is bound from DAG anchor nodes. Entity spatial relationships are established: 'robot_001 is in laboratory_001', 'crystal_001 is on a surface in laboratory_001'. The scene_declaration.relationships array is populated."
  note "Yax (crystallize): Scene structure crystallized. Essential entities confirmed; decorative or redundant entities pruned. RESOLVE_ACTION fires: DAG edges become scene_action declarations. The scene_declaration.actions array is finalized."
  note "Sek (compose): The 5-basis maps to scene composition: proposed_mechanism=primary_action_sequence (the main narrative chain), competing_explanations=alternative_scene_interpretations (what else could this input be?), context=scene_environment, predicted_outcome=expected_visual_state_after_all_actions, observed_feedback=actual_rendered_output_if_prior_scene_exists. The panel sequence is composed from the action sequence."
  note "Ch'en (verify): Scene coherence verified. All panel entity_ids in scene_declaration.entities? All action actors/targets declared? All lighting transitions in environment.lighting? Generation requests with status=declared that need model_request gate are flagged as semantic gaps — question_only gate may ask for missing visual specifications. Ch'en does NOT invoke generation gates."
  note "Xul (emit): COMPILE_SCENE fires → panel_sequence assembled. EMIT_SCENE fires → panel_sequence handed to vector-bind compositor. If any entity has generation.status=declared (not fulfilled), the scene emits with a gap indicator at that entity's position — not a blank panel, but a declared-but-unfulfilled placeholder."

  # ==========================================================
  # VALIDATION SCENARIO
  # Input: "A robot walks into a laboratory, picks up a glowing crystal, and the lights turn red."
  # This is the contract's acceptance test. It must resolve completely from semantic input
  # to a typed three-panel scene_declaration. Neither procedural nor generative capabilities
  # are claimed until implemented. The scene_declaration itself is the proof of work.
  # ==========================================================

  note "VALIDATION — Input: 'A robot walks into a laboratory, picks up a glowing crystal, and the lights turn red.'"
  note "VALIDATION — Declared entities:"
  note "  robot_001: class=character, subclass=character.robot, appearance='mechanical_humanoid', persistent_identity=true, spatial_layer=foreground, generation={ mode=procedural|model_request, authority=image_generation_only, asset_ref=null, status=declared }"
  note "  crystal_001: class=object, subclass=object.artifact, appearance='glowing_crystal', persistent_identity=true, spatial_layer=midground, generation={ mode=procedural|model_request, authority=image_generation_only, asset_ref=null, status=declared }, appearance_state_variants=['default','activated']"
  note "  laboratory_001: environment, type=laboratory, lighting={ initial:'standard', transitions:[{ at_action:'action_003', to:'red', duration_ms:800 }] }, atmosphere='clinical and sterile'"
  note "VALIDATION — Declared actions:"
  note "  action_001: actor=robot_001, verb=enter, target=laboratory_001, duration=2000. Relationship created: contains(laboratory_001, robot_001)"
  note "  action_002: actor=robot_001, verb=pick_up, target=crystal_001, duration=1500. Relationship created: holds(robot_001, crystal_001)"
  note "  action_003: actor=crystal_001, verb=activate, target=laboratory_001, duration=800. Effect: { target=laboratory_001, property=lighting.state, from='standard', to='red', duration_ms=800 }. Relationship created: causes(crystal_001, lighting_change)"
  note "VALIDATION — Three-panel comic output:"
  note "  panel_1: action=action_001, entities_present=[robot_001, laboratory_001], camera=wide, duration=2000, caption='The robot enters the abandoned laboratory.'"
  note "  panel_2: action=action_002, entities_present=[robot_001, crystal_001, laboratory_001], camera=medium, duration=1500, caption='It reaches for the glowing crystal.'"
  note "  panel_3: action=action_003, entities_present=[robot_001, crystal_001, laboratory_001], camera=wide, duration=1500, caption='The lights turn red.'"
  note "VALIDATION — Persistent identity: robot_001 in panel_1 and panel_3 share entity_id. Once asset_ref is fulfilled, both panels use the same visual asset. The robot looks the same across all three panels."
  note "VALIDATION — GENERATION GAP (declared, not claimed): Templates for character.robot and object.artifact.glowing_crystal are NOT yet declared in asset-registry.gml. These are generation_request.status=declared entries. Neither procedural nor model_request generation is available until (a) templates are written and tested, or (b) the image_generation_only gate is implemented and connected to an image model endpoint."
  note "VALIDATION — GATE GAP (declared, not claimed): image_generation_only gate (AuthorityGate id=31) is declared with status=declared. No image model is connected to this gate. Status must be 'implemented' before any model_request generation is available."
  note "VALIDATION — What this contract proves: a semantic sentence can be fully resolved into a typed scene_declaration with consistent entities, an environment, an action sequence, spatial relationships, and a three-panel composition. The pipeline from semantic input to scene_declaration is complete. The gap between scene_declaration and visual output (asset generation) is explicitly named, not papered over."
]
