graph [
  schema "gml-registry/1"
  graph_id "registry/gml-visual-grammar"
  extension [ schema_id "kuhul.scene.visual-grammar/1" owner "kuhul.scene" ]

  resolver [ scheme "kuhul" kind "node_addressable" ]
  resolver [ scheme "gml"   kind "whole_graph" ]

  requires [ schema_id "kuhul.scene.grammar/1"
             reason "scene_entity, scene_environment, and generation_request are the inputs to visual resolution" ]
  requires [ schema_id "kuhul.scene.asset-registry/1"
             reason "template_record is looked up here by entity subclass for procedural generation" ]
  requires [ schema_id "kuhul.viewer.vector-bind/1"
             reason "channel_assignment declares how semantic properties map to compositor RGBA channels" ]

  # Pipeline position:
  # Scene Grammar (scene_entity, scene_environment) → VISUAL GRAMMAR (this contract)
  #   → Asset Registry (template lookup)
  #   → visual_spec (drawable SVG specification)
  #   → Scene Assembly (COMPILE_SCENE) → Vector-bind Compositor → SVG / Comic / Reel / Game
  #
  # Visual grammar converts semantic declarations into drawable specifications.
  # It does not draw. It resolves WHAT to draw and HOW to construct it.
  # The actual SVG markup is produced by the renderer consuming visual_spec.
  # feColorMatrix (vector-bind) is a compositor downstream — it transforms colors on
  # already-drawn elements. Visual grammar declares those elements first.

  # ==========================================================
  # CONTRACTS
  # ==========================================================

  contract [ name "visual_spec"
             required "entity_id" required "template_ref" required "elements"
             required "bbox" required "spatial_layer" required "appearance_state" ]

  contract [ name "procedural_template"
             required "id" required "entity_subclass" required "elements"
             required "bbox" required "parameterizable" ]

  contract [ name "model_prompt_spec"
             required "entity_id" required "prompt" required "style_constraints"
             required "output_format" ]

  contract [ name "visual_resolution"
             required "entity_id" required "mode" required "result_spec" ]

  contract [ name "channel_assignment"
             required "entity_id" required "R" required "G" required "B" required "A" ]

  contract [ name "lighting_visual"
             required "environment_id" required "state" required "overlay_spec" ]

  # ==========================================================
  # FIELDS — visual_spec
  # ==========================================================

  field [ name "entity_id"      type "string"  applies_to "visual_spec"
          note "The semantic entity this visual_spec renders. Links back to scene_entity.entity_id. Immutable." ]

  field [ name "template_ref"   type "string"  applies_to "visual_spec"
          note "Reference to the template_record in asset-registry.gml that was used to produce this spec. For model_request generation: null until asset is fulfilled." ]

  field [ name "elements"       type "array"   applies_to "visual_spec"
          note "Ordered list of SVGElement declarations composing this entity's visual representation. Each element has: { kind, id_suffix, attributes, style, note }. The renderer instantiates these in order." ]

  field [ name "bbox"           type "object"  applies_to "visual_spec"
          note "Bounding box in local coordinate space: { x, y, width, height }. Origin (0,0) is the entity's anchor point (typically center-bottom for characters, center for objects). The compositor uses bbox for positioning and camera framing." ]

  field [ name "spatial_layer"  type "enum"    applies_to "visual_spec"
          values "background" "midground" "foreground" "overlay" "ui"
          note "Inherited from scene_entity.spatial_layer. Determines draw order in the compositor." ]

  field [ name "appearance_state" type "string" applies_to "visual_spec"
          note "The appearance state this visual_spec renders: 'default', 'activated', 'damaged', 'held'. An entity with persistent_identity may have multiple visual_specs — one per appearance_state — but all share the same entity_id and template_ref." ]

  field [ name "instance_params" type "object"  applies_to "visual_spec"
          note "Per-instance overrides applied to the template. { scale, fill_color, opacity, pose_variant }. These are the parameterizable properties declared in the template_record." ]

  # ==========================================================
  # FIELDS — procedural_template
  # ==========================================================

  field [ name "id"              type "string"  applies_to "procedural_template"
          note "Stable template id: 'template:robot-silhouette-v1'. Used as the generation_request.template value in scene_entity declarations." ]

  field [ name "entity_subclass" type "string"  applies_to "procedural_template"
          note "The entity subclass this template serves: 'character.robot', 'object.artifact', 'environment.laboratory'. One template per subclass per version." ]

  field [ name "elements"        type "array"   applies_to "procedural_template"
          note "The SVG element declarations that compose this template. Each element: { kind, id_suffix, attributes, style, note }. id_suffix is appended to entity_id at instantiation time to produce unique element ids." ]

  field [ name "bbox"            type "object"  applies_to "procedural_template"
          note "Canonical bounding box for this template at scale=1.0. The compositor uses this for positioning. { x, y, width, height } in local coordinates with anchor at (0,0)." ]

  field [ name "parameterizable" type "array"   applies_to "procedural_template"
          note "List of instance-overridable properties: [ 'fill_color', 'scale', 'opacity', 'pose_variant' ]. An instance may override any declared parameterizable property. Properties not in this list are fixed." ]

  field [ name "appearance_states" type "array"  applies_to "procedural_template"
          note "List of appearance states this template handles: ['default', 'activated']. Each state may have element-level overrides declared in state_overrides." ]

  field [ name "state_overrides" type "object"  applies_to "procedural_template"
          note "Per-state element attribute overrides: { 'activated': { '#chest-light': { fill: '#ff4040', r: 8 } } }. When an entity's appearance_state changes, these overrides are applied to the base template elements." ]

  field [ name "version"         type "string"  applies_to "procedural_template"
          note "Template version: 'v1', 'v2'. Asset registry tracks all versions. Scene_entity declarations pin to a specific version via template_ref." ]

  # ==========================================================
  # FIELDS — model_prompt_spec
  # ==========================================================

  field [ name "entity_id"       type "string"  applies_to "model_prompt_spec" ]

  field [ name "prompt"          type "string"  applies_to "model_prompt_spec"
          note "The semantic prompt sent to the image model. Constructed from: entity.appearance + environment context + style_constraints. Must not include KUHUL internal state, DAG weights, session history, or wave lattice coordinates. The prompt is a natural-language visual description only." ]

  field [ name "style_constraints" type "array" applies_to "model_prompt_spec"
          note "Declared visual style constraints that must hold across all model_request generations for this scene: ['consistent_robot_design', 'geometric_aesthetics', 'dark_lab_palette']. Style constraints are what make entity_identity persist visually when model generation is used. Each constraint is a named rule, not a pixel specification." ]

  field [ name "output_format"   type "enum"    applies_to "model_prompt_spec"
          values "svg_path" "png_embedded" "svg_group"
          note "Required output format from the image model. svg_path: a scalable path for direct compositor use. png_embedded: a rasterized image embedded via SVG <image>. svg_group: a full SVG group matching the entity_subclass structure. svg_path is preferred for consistency with the procedural route." ]

  field [ name "size_hint"       type "object"  applies_to "model_prompt_spec"
          note "Suggested output dimensions: { width, height }. Derived from template.bbox at the declared scene scale. The model may produce a different size; the compositor scales to fit." ]

  # ==========================================================
  # FIELDS — visual_resolution
  # ==========================================================

  field [ name "entity_id" type "string"  applies_to "visual_resolution" ]

  field [ name "mode"      type "enum"    applies_to "visual_resolution"
          values "procedural" "model_request"
          note "The resolution mode applied. Matches generation_request.mode. If procedural fails (template not found), mode may fall back to model_request if that gate is available." ]

  field [ name "result_spec" type "ref:visual_spec" applies_to "visual_resolution"
          note "The visual_spec produced by this resolution. null if the resolution has not yet been attempted or if generation is pending." ]

  field [ name "status"    type "enum"    applies_to "visual_resolution"
          values "pending" "resolved" "failed" "gap"
          note "pending: template lookup has not run. resolved: visual_spec is populated. failed: template not found and model_request gate is unavailable. gap: entity_id has no matching template and no fallback — scene emits with a placeholder." ]

  # ==========================================================
  # FIELDS — channel_assignment
  # ==========================================================

  field [ name "entity_id" type "string"  applies_to "channel_assignment" ]
  field [ name "R"         type "string"  applies_to "channel_assignment"
          note "Semantic property mapped to the R (red) channel. For scene entities: entity presence/foreground weight. For the compositor (vector-bind): proposed_mechanism." ]
  field [ name "G"         type "string"  applies_to "channel_assignment"
          note "Semantic property mapped to the G (green) channel. For scene entities: relation density / branch count. For the compositor: competing_explanations weight." ]
  field [ name "B"         type "string"  applies_to "channel_assignment"
          note "Semantic property mapped to the B (blue) channel. For scene entities: environment depth / context. For the compositor: context (keyable)." ]
  field [ name "A"         type "string"  applies_to "channel_assignment"
          note "Semantic property mapped to the A (alpha) channel. For scene entities: generation status (fulfilled=1.0, pending=0.3, gap=0.0). For the compositor: delta(predicted-observed)." ]

  # ==========================================================
  # FIELDS — lighting_visual
  # ==========================================================

  field [ name "environment_id" type "string"  applies_to "lighting_visual" ]
  field [ name "state"          type "string"  applies_to "lighting_visual"
          note "The lighting state name: 'standard', 'red', 'dim', 'bioluminescent'. Must match a declared value in scene_environment.lighting." ]
  field [ name "overlay_spec"   type "object"  applies_to "lighting_visual"
          note "SVG overlay applied to represent this lighting state: { kind: 'rect', fill: color, opacity: float, blend_mode: string }. For 'red': { kind: 'rect', x: 0, y: 0, width: '100%', height: '100%', fill: '#ff0000', opacity: 0.3, blend_mode: 'multiply' }. The overlay is applied as the top layer of the environment assembly before foreground entities are drawn." ]
  field [ name "feColorMatrix_bias" type "array" applies_to "lighting_visual"
          note "Optional: 20-element feColorMatrix values that bias the compositor for this lighting state. For 'red': biases R channel up. Applies to the vector-bind compositor layer, downstream of scene assembly. This is a declared bias, not an automatic override — the compositor applies it only when this lighting state is active." ]

  # ==========================================================
  # NODE TYPES — SVG element kinds
  # ==========================================================

  node [ id 1  kind "SVGElementKind"  name "circle"
         attributes "cx" "cy" "r" "fill" "stroke" "stroke-width" "opacity" ]
  node [ id 2  kind "SVGElementKind"  name "rect"
         attributes "x" "y" "width" "height" "rx" "ry" "fill" "stroke" "stroke-width" "opacity" ]
  node [ id 3  kind "SVGElementKind"  name "polygon"
         attributes "points" "fill" "stroke" "stroke-width" "opacity" ]
  node [ id 4  kind "SVGElementKind"  name "line"
         attributes "x1" "y1" "x2" "y2" "stroke" "stroke-width" "opacity" ]
  node [ id 5  kind "SVGElementKind"  name "path"
         attributes "d" "fill" "stroke" "stroke-width" "opacity" ]
  node [ id 6  kind "SVGElementKind"  name "g"
         attributes "id" "class" "transform" "opacity" "filter"
         note "Group container. Used as the root element of every entity visual_spec. All entity elements are children of a root <g> with id=entity_id." ]
  node [ id 7  kind "SVGElementKind"  name "image"
         attributes "href" "x" "y" "width" "height" "preserveAspectRatio"
         note "Used to embed model_request generated images. href is the asset_ref after generation is fulfilled." ]
  node [ id 8  kind "SVGElementKind"  name "filter_def"
         attributes "id" "x" "y" "width" "height"
         note "An SVG <filter> definition used for glow, shadow, or blur effects. Declared inline in the visual_spec defs block. The filter id is scoped to the entity_id to prevent collisions." ]

  # ==========================================================
  # NODE TYPES — visual resolution procedures
  # ==========================================================

  node [ id 20  kind "ResolutionProcedure"  name "lookup_template"
         input "entity.subclass + entity.appearance_state"
         output "template_record | null"
         authority "declaration_only"
         note "Look up the template_record in asset-registry.gml by entity.subclass. If a matching template exists, proceed to instantiate_template. If not, declare a generation gap: status=gap. No fallback to model_request is automatic — explicit gate authorization is required for the fallback." ]

  node [ id 21  kind "ResolutionProcedure"  name "instantiate_template"
         input "template_record + entity.instance_params"
         output "visual_spec"
         authority "declaration_only"
         note "Apply instance_params to the template's parameterizable properties. Substitute entity_id into element id_suffix fields. Apply state_overrides for the entity's appearance_state. Return a fully-specified visual_spec with all element attributes resolved to concrete values. No model invocation." ]

  node [ id 22  kind "ResolutionProcedure"  name "construct_prompt"
         input "entity.appearance + environment.type + scene.context"
         output "model_prompt_spec"
         authority "declaration_only"
         note "Construct the model_request prompt from semantic inputs. entity.appearance is the primary description. environment.type provides context ('robot in a laboratory' vs. 'robot in a forest'). scene.context is the narrative role ('the robot is the protagonist'). The prompt does NOT include DAG weights, well depths, or KUHUL internal state." ]

  node [ id 23  kind "ResolutionProcedure"  name "apply_lighting"
         input "environment.lighting.state + scene_assembly_output"
         output "lit_scene_assembly"
         authority "composition_only"
         note "Apply the lighting_visual overlay to the composed scene. The overlay is added as the topmost background layer, below foreground entities. The feColorMatrix_bias is passed to the vector-bind compositor for channel-level tinting. This procedure runs in scene assembly, not in visual grammar — it is declared here for cross-reference." ]

  # ==========================================================
  # CONSTRAINTS
  # ==========================================================

  constraint [
    name "visual_spec_requires_resolved_template"
    predicate "template_ref_not_null"
    arity 1
    scope "visual_spec"
    note "A visual_spec.template_ref must be a valid template id in asset-registry.gml. A visual_spec with template_ref=null is in 'pending' or 'gap' state — it may not be passed to COMPILE_SCENE until the template is resolved or the generation gate is fulfilled."
    authority "declaration_only"
  ]

  constraint [
    name "entity_id_binds_to_one_template_per_subclass"
    predicate "template_binding_stable"
    arity 1
    scope "visual_spec"
    note "An entity_id may only bind to one template_ref per entity_subclass per scene. Once robot_001 is resolved to 'template:robot-silhouette-v1', all subsequent visual_specs for robot_001 must use the same template_ref within that scene. Template switching requires explicit scene re-declaration. This enforces visual persistent identity through the template binding."
    authority "declaration_only"
  ]

  constraint [
    name "model_prompt_must_not_include_internal_state"
    predicate "prompt_field_bounded"
    arity 1
    scope "model_prompt_spec"
    note "The model_prompt_spec.prompt field must not include: DAG node weights, well depth values, KUHUL phase names, vector-bind channel values, or session identifiers. The prompt is a natural-language visual description. KUHUL internal state is not a visual concept and must not be transmitted to the image model."
    authority "declaration_only"
  ]

  constraint [
    name "channel_assignment_is_scene_scoped"
    predicate "channel_map_per_scene"
    arity 1
    scope "channel_assignment"
    note "Channel assignments are per-scene, not per-entity. All entities in a scene share the same channel_assignment semantics. The vector-bind compositor applies one feColorMatrix to the whole scene overlay — entities do not have independent channel maps. Per-entity color variation is achieved through instance_params (fill_color), not through separate channel assignments."
    authority "declaration_only"
  ]

  constraint [
    name "lighting_state_names_must_match_environment_declaration"
    predicate "ref_exists_in_environment"
    arity 1
    scope "lighting_visual"
    note "A lighting_visual.state value must match a state name in the parent scene_environment.lighting declaration (either initial or a transitions.to value). An undeclared lighting state cannot produce a lighting_visual. This prevents the visual grammar from silently inventing lighting states that the scene grammar did not declare."
    authority "declaration_only"
  ]

  constraint [
    name "gap_entity_emits_placeholder_not_blank"
    predicate "gap_has_declared_placeholder"
    arity 1
    scope "visual_resolution"
    note "An entity with status=gap must still produce a visual output — a declared placeholder (a labeled bounding box, a question-mark silhouette, or a dotted outline). The scene must not emit a blank region where an unresolved entity should appear. The placeholder signals 'this entity exists but has no visual yet' — semantically distinct from 'this entity is absent from this panel'."
    authority "declaration_only"
  ]

  # ==========================================================
  # OPERATORS
  # ==========================================================

  operator [
    name "RESOLVE_VISUAL"
    signature "scene_entity → visual_spec"
    authority "declaration_only"
    note "Top-level visual resolution. Runs lookup_template; on success runs instantiate_template; on failure marks status=gap and returns a placeholder visual_spec. For model_request entities: runs construct_prompt, marks status=pending until the generation gate is fulfilled. RESOLVE_VISUAL is the entry point for the visual grammar pipeline."
  ]

  operator [
    name "INSTANTIATE_TEMPLATE"
    signature "template_record + instance_params → visual_spec"
    authority "declaration_only"
    note "Applies instance_params to template's parameterizable fields. Resolves state_overrides for the current appearance_state. Generates unique element ids by appending entity_id to each element's id_suffix. Returns a concrete visual_spec with all attribute values resolved. Pure data transformation — no rendering, no model invocation."
  ]

  operator [
    name "COMPOSE_CHANNEL_MAP"
    signature "scene_declaration → channel_assignment"
    authority "declaration_only"
    note "Builds the channel_assignment for the scene based on the semantic state of its entities. R = max(entity presence weights). G = competing_explanation density. B = environment depth. A = generation fulfillment ratio (all entities fulfilled → A approaches 1.0; pending or gap entities reduce A). Passes channel_assignment to vector-bind compositor."
  ]

  operator [
    name "APPLY_LIGHTING_OVERLAY"
    signature "lighting_visual → scene_assembly_layer"
    authority "composition_only"
    note "Renders the lighting overlay over the environment layer. For 'standard': no overlay. For 'red': semi-transparent red rect at 0.3 opacity with multiply blend. For 'dim': dark overlay at 0.5 opacity. The overlay is a separate SVG layer between environment and foreground entities. feColorMatrix_bias is forwarded to the vector-bind compositor."
  ]

  # ==========================================================
  # PLACEHOLDER SPEC — for gap entities
  # ==========================================================

  note "PLACEHOLDER SPEC: When an entity has status=gap, the visual_spec emits a placeholder group:"
  note "  elements: [ { kind:'rect', id_suffix:'bbox', attributes:{ x:-30, y:-50, width:60, height:100, rx:4, fill:'none', stroke:'#ff6b35', stroke-width:2, stroke-dasharray:'8 4' } }, { kind:'text', id_suffix:'label', attributes:{ x:0, y:0, text-anchor:'middle', fill:'#ff6b35', font-size:10 }, content:'?' } ]"
  note "  bbox: { x:-30, y:-50, width:60, height:100 }"
  note "  The orange dashed rectangle signals 'semantic entity declared, visual not yet resolved'. It is never invisible."

  # ==========================================================
  # PHASE CORRESPONDENCE
  # ==========================================================

  note "Visual grammar runs entirely within the Ch'en verification phase. By Ch'en, scene_grammar has resolved all entities (Pop), bound the environment (Wo), crystallized the action structure (Yax), and composed the panel sequence (Sek). Ch'en runs RESOLVE_VISUAL for each entity: lookup → instantiate (or gap). Entities with status=gap trigger question_only gate if appearance is ambiguous, or proceed with placeholder if appearance is declared but template is missing."
  note "COMPOSE_CHANNEL_MAP runs at Xul alongside COMPILE_SCENE. The channel_assignment is forwarded to the vector-bind compositor as the scene's semantic projection metadata."

  # ==========================================================
  # VERTICAL SLICE STATUS
  # ==========================================================

  note "FIRST VERTICAL SLICE: Semantic sentence → DAG → scene_grammar → visual_grammar → procedural SVG → three-panel animated comic."
  note "Procedural route for character.robot: template:robot-silhouette-v1 declared in asset-registry.gml. RESOLVE_VISUAL → lookup_template(character.robot) → found → instantiate_template → visual_spec resolved. Status: declared (template exists in asset-registry.gml)."
  note "Procedural route for object.artifact.glowing_crystal: template:crystal-glow-v1 declared in asset-registry.gml. Status: declared."
  note "Procedural route for environment.laboratory: template:laboratory-bg-v1 declared in asset-registry.gml. Status: declared."
  note "Model_request route: construct_prompt is declared. image_generation_only gate is declared. Gate is NOT yet wired to an image model endpoint. Status: declared."
  note "The first vertical slice closes the procedural generation gap. The model_request gap remains open."
]
