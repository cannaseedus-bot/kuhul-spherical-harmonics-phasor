graph [
  schema "gml-registry/1"
  graph_id "registry/gml-world-grammar"
  extension [ schema_id "kuhul.world.grammar/1" owner "kuhul.world" ]

  resolver [ scheme "kuhul" kind "node_addressable" ]
  resolver [ scheme "gml"   kind "whole_graph" ]

  requires [ schema_id "kuhul.scene.grammar/1"
             reason "scene_entity.position_anchor references world anchor points; world_declaration does not own entity_ids" ]
  requires [ schema_id "kuhul.scene.output/1"
             reason "scene-output.gml assembles the world geometry layer beneath the entity layer; output_declaration gains a world_ref field via this contract" ]
  requires [ schema_id "kuhul.scene.timeline-grammar/1"
             reason "entity tracks and world motion run in the same requestAnimationFrame loop; they are independent but synchronized" ]

  # World vs. Scene — the critical distinction:
  #   scene-grammar.gml declares WHO is here and WHAT they do.
  #   world-grammar.gml declares WHERE they are — the spatial container.
  #
  # The scene does not own the world. The world does not own the scene.
  # They are connected through position_anchor references:
  #   scene_entity.position_anchor = "road_center"
  #   → world_declaration.anchor["road_center"] → screen_x, screen_y
  #
  # Motion models are declared on the world, not on the entity:
  #   motion_model=environment_scroll means the world geometry moves,
  #   not the entity. The entity stays at its anchor screen position.
  #   The road scrolls. The tunnel frames expand. The side panels blur past.
  #   The robot stays at center screen.
  #
  # This is the key to continuous animation without per-frame synthesis:
  #   generate the world geometry ONCE, then run its motion parameters
  #   every requestAnimationFrame tick. No new SVG elements created per frame —
  #   existing elements have their attributes updated.
  #
  # Two animation loops coexist in the render loop:
  #   Loop A — entity animation: driven by timeline_declaration + entity_track + INTERPOLATE
  #             reads keyframe data, writes entity element attributes
  #   Loop B — world animation: driven by motion_declaration + motion parameters
  #             advances phase offsets, writes world geometry element attributes
  #   Both loops share one requestAnimationFrame callback.
  #   Loop A writes to entity layer elements. Loop B writes to world layer elements.
  #   They share no DOM elements.
  #
  # Pipeline position:
  #   semantic state → scene_declaration + world_declaration
  #     → COMPILE_WORLD → world geometry SVG elements (the spatial layer)
  #     → scene-output.gml assembles:
  #         [world geometry layer] ← Loop B updates
  #         [entity layer]         ← Loop A updates
  #         [semantic-overlay]     ← renderVectorBind updates
  #         [compositor filter]    ← APPLY_COMPOSITOR updates

  # ==========================================================
  # CONTRACTS
  # ==========================================================

  contract [ name "world_declaration"
             required "world_id" required "geometry" required "projection" required "motion" required "camera" ]

  contract [ name "geometry_spec"
             required "type" required "dimensions" required "surfaces" required "anchors" ]

  contract [ name "surface_declaration"
             required "role" required "material_ref" required "motion_binding" ]

  contract [ name "tunnel_frame_spec"
             required "frame_count" required "vp" required "shape" required "animation" ]

  contract [ name "motion_declaration"
             required "model" required "speed" required "loop" ]

  contract [ name "camera_declaration"
             required "mode" required "follow_entity" required "vp" ]

  contract [ name "world_anchor"
             required "name" required "screen_x_norm" required "screen_y_norm" ]

  contract [ name "connected_space"
             required "from_world" required "to_world" required "portal_role" ]

  # ==========================================================
  # FIELDS — world_declaration
  # ==========================================================

  field [ name "world_id"      type "string"              applies_to "world_declaration" ]
  field [ name "geometry"      type "ref:geometry_spec"   applies_to "world_declaration" ]
  field [ name "projection"    type "ref:ProjectionMode"  applies_to "world_declaration" ]
  field [ name "motion"        type "ref:motion_declaration" applies_to "world_declaration" ]
  field [ name "camera"        type "ref:camera_declaration" applies_to "world_declaration" ]
  field [ name "scene_width"   type "integer"             applies_to "world_declaration"
          default 640
          note "Scene reference width in px. All normalized coordinates (screen_x_norm, vp.x) are relative to this." ]
  field [ name "scene_height"  type "integer"             applies_to "world_declaration"
          default 360
          note "Scene reference height in px." ]
  field [ name "world_layer_id" type "string"             applies_to "world_declaration"
          note "DOM id of the SVG <g> that contains all world geometry elements. Convention: '{world_id}-layer'. This group sits BELOW the entity layer and BELOW the semantic-overlay in the stacking order." ]

  # ==========================================================
  # FIELDS — geometry_spec
  # ==========================================================

  field [ name "type"       type "ref:GeometryType"    applies_to "geometry_spec" ]
  field [ name "dimensions" type "object"              applies_to "geometry_spec"
          note "{ width_world, height_world, depth_world } — world-space units (not screen pixels). Used by GENERATE_GEOMETRY to compute surface polygon points via the declared projection. For corridors: depth_world is the visual depth of the tunnel (how many frames are shown at once)." ]
  field [ name "surfaces"   type "array"               applies_to "geometry_spec"
          note "List of surface_declaration objects. The surfaces that form the spatial container: floor, ceiling, walls. Each surface is a polygon or set of polygons in screen space after projection." ]
  field [ name "anchors"    type "array"               applies_to "geometry_spec"
          note "List of world_anchor objects. These are the named positions where scene_entities can stand/be placed. Scene-grammar references these names via scene_entity.position_anchor." ]
  field [ name "tunnel_frames" type "ref:tunnel_frame_spec" applies_to "geometry_spec"
          note "Required when geometry.type=corridor. Declares the repeating perspective frame rings that create the tunnel-rush illusion. Not present for other geometry types." ]

  # ==========================================================
  # FIELDS — surface_declaration
  # ==========================================================

  field [ name "role"           type "ref:SurfaceRole" applies_to "surface_declaration" ]
  field [ name "material_ref"   type "string"          applies_to "surface_declaration"
          note "Reference to a material declaration (material-grammar.gml, not yet written). For the first vertical slice: material_ref names an inline material from the material_inline field, or a template from asset-registry.gml extended surface templates." ]
  field [ name "material_inline" type "object"         applies_to "surface_declaration"
          note "Inline material declaration when material-grammar.gml is not yet available. { fill, stroke, pattern_id, opacity, blur_px }. Used for the first-slice world templates." ]
  field [ name "motion_binding"  type "object"         applies_to "surface_declaration"
          note "How this surface animates under the world's motion_model. { axis: 'x'|'y'|'scale'|'none', rate_multiplier: float, loop_at_px: int }. axis=y means the surface scrolls on the Y axis (road stripes). axis=x means the surface translates horizontally (side walls moving outward). axis=scale means the surface scales from the VP (tunnel frames). axis=none means the surface is static (ceiling panels, distant background)." ]
  field [ name "scroll_elements" type "array"          applies_to "surface_declaration"
          note "For surfaces with repeating elements that scroll (road stripes, ceiling lights): declares the set of SVG elements that cycle. Each element has { id, initial_offset_px } where initial_offset_px staggers them along the scroll axis. The renderer advances each element's offset by rate_multiplier × base_speed per frame, resetting to loop_at_px when exceeded." ]

  # ==========================================================
  # FIELDS — tunnel_frame_spec
  # ==========================================================

  field [ name "frame_count"  type "integer"  applies_to "tunnel_frame_spec"
          default 7
          note "Number of simultaneous tunnel frame rings visible. 7 gives a dense tunnel effect. Each frame is at a different phase offset (evenly distributed: phase_i = i / frame_count)." ]
  field [ name "vp"           type "object"   applies_to "tunnel_frame_spec"
          note "{ x: normalized, y: normalized } — vanishing point in normalized screen coords. For the cyber_tunnel: { x: 0.5, y: 0.35 }. Screen coords: vp_px = { x: scene_width * vp.x, y: scene_height * vp.y }." ]
  field [ name "shape"        type "object"   applies_to "tunnel_frame_spec"
          note "Declares the frame polygon at scale=1.0 (full screen). { type: 'octagon'|'rectangle'|'arch', chamfer_norm: float, aspect_ratio: float }. For cyber_tunnel: { type: 'octagon', chamfer_norm: 0.08, aspect_ratio: 1.33 }. chamfer_norm is the chamfer size as a fraction of the shorter dimension." ]
  field [ name "animation"    type "object"   applies_to "tunnel_frame_spec"
          note "{ scroll_rate: float, min_scale: float, fade_start: float, fade_end: float, stroke_color: string, stroke_width_px: float }. scroll_rate: phase advance per frame (at 60fps). min_scale: scale at phase=0 (near VP, almost invisible — typically 0.02). fade_start: opacity=1 until this phase. fade_end: opacity=0 at this phase (frame disappears as it reaches screen edge). stroke_color: neon border color. stroke_width_px: frame border width in screen pixels at scale=1.0." ]
  field [ name "depth_rings"  type "integer"  applies_to "tunnel_frame_spec"
          default 0
          note "If > 0: additional solid cross-rings at fixed depth intervals (every depth_world / depth_rings world units). These are static rings (no phase animation) that anchor the tunnel walls visually. Set to 0 for pure frame-only tunnels." ]

  # ==========================================================
  # FIELDS — motion_declaration
  # ==========================================================

  field [ name "model"       type "ref:MotionModel" applies_to "motion_declaration" ]
  field [ name "speed"       type "float"           applies_to "motion_declaration"
          default 1.0
          note "Base speed multiplier. Applied to all surface motion_binding.rate_multiplier values. speed=1.0 is the canonical reference speed — a moderate forward movement. speed=2.0 is fast; speed=0.5 is slow cruise. The semantic meaning of 'speed' is contextual: for environment_scroll, it is the apparent forward velocity of the subject through the world." ]
  field [ name "loop"        type "boolean"         applies_to "motion_declaration"
          default true
          note "Whether the world motion loops. For environment_scroll with loop=true: scroll elements reset their offset when they cross loop_at_px. This creates infinite apparent motion with a fixed number of SVG elements. loop=false: world motion stops when scroll elements reach their maximum offset (used for entering/exiting tunnel transitions)." ]
  field [ name "direction"   type "enum"            applies_to "motion_declaration"
          values "forward" "backward" "left" "right" "up" "down"
          default "forward"
          note "For environment_scroll: the direction the WORLD moves relative to the subject. forward=world moves toward viewer (tunnel rushes toward camera). backward=world recedes. left/right=lateral scroll (side-scroller). up/down=vertical scroll." ]
  field [ name "acceleration" type "object"         applies_to "motion_declaration"
          note "Optional: { type: 'constant'|'ease-in'|'ease-out', duration_ms: int }. Declares how speed changes at the start (ease-in) or end (ease-out) of a world_declaration segment. Constant = no acceleration. Used for entering/exiting scenes." ]

  # ==========================================================
  # FIELDS — camera_declaration
  # ==========================================================

  field [ name "mode"          type "ref:CameraMode" applies_to "camera_declaration" ]
  field [ name "follow_entity"  type "string"         applies_to "camera_declaration"
          note "entity_id of the subject the camera follows. For third_person: camera stays behind the entity. For first_person: camera is at entity's head position (entity itself is not rendered, or rendered as hands/arms only). For fixed: follow_entity is ignored." ]
  field [ name "vp"             type "object"         applies_to "camera_declaration"
          note "{ x: normalized, y: normalized } — vanishing point for the camera projection. For third_person looking forward: vp typically matches tunnel_frame_spec.vp. The subject is positioned on or near the vp.x axis, below vp.y (since the camera looks slightly down at the subject)." ]
  field [ name "offset"         type "object"         applies_to "camera_declaration"
          note "{ x_norm, y_norm } — camera offset from follow_entity in screen-normalized units. For third_person motorcycle: { x_norm: 0, y_norm: 0.37 } places the camera slightly above and behind, so the entity appears at ~72% down the screen." ]

  # ==========================================================
  # FIELDS — world_anchor
  # ==========================================================

  field [ name "name"          type "string" applies_to "world_anchor" ]
  field [ name "screen_x_norm" type "float"  applies_to "world_anchor"
          note "Normalized X position on screen (0=left, 1=right). For road_center: 0.5." ]
  field [ name "screen_y_norm" type "float"  applies_to "world_anchor"
          note "Normalized Y position on screen (0=top, 1=bottom). For road_center in the tunnel scene: 0.72 — the robot's feet position in the lower third of the frame." ]
  field [ name "world_z_norm"  type "float"  applies_to "world_anchor"
          default 0.0
          note "Normalized depth (0=near/camera, 1=vanishing point). Used for entity scale in perspective mode: entity_scale = lerp(1.0, min_scale, world_z_norm). For foreground anchors: 0.0 (full scale). For distant anchors: closer to 1.0 (reduced scale)." ]

  # ==========================================================
  # NODE TYPES — geometry types
  # ==========================================================

  node [ id 1  kind "GeometryType"  name "corridor"
         description "Linear passage with walls, floor, ceiling, and tunnel frame rings. The canonical geometry for forward-motion scenes."
         surfaces_required "floor ceiling left_wall right_wall"
         tunnel_frames_required true
         note "A corridor extends toward a vanishing point. The walls are drawn as perspective trapezoids converging at VP. The floor and ceiling complete the box. Tunnel frames (repeating octagonal/rectangular borders) reinforce the depth illusion." ]

  node [ id 2  kind "GeometryType"  name "room"
         description "Enclosed space with four walls, floor, ceiling. Static camera. No tunnel frames."
         surfaces_required "floor ceiling left_wall right_wall back_wall"
         tunnel_frames_required false
         note "Used for indoor scenes: laboratory, control room, interior environments from scene-grammar. The laboratory_001 from asset-registry.gml is effectively a room world with static geometry. This geometry type unifies asset-registry.gml environmental backgrounds with the world grammar." ]

  node [ id 3  kind "GeometryType"  name "open_space"
         description "Exterior environment: sky, ground plane, distant horizon. No ceiling surface."
         surfaces_required "floor ambient"
         tunnel_frames_required false
         note "Sky gradient + ground plane. Left/right walls are replaced by a continuous horizon. The ambient surface is a gradient rect covering the full scene background. Used for outdoor scenes: roads, fields, urban streets without tunnel structure." ]

  node [ id 4  kind "GeometryType"  name "hub"
         description "Central junction connecting multiple corridors. Camera can pan to face any connected portal."
         surfaces_required "floor ceiling"
         tunnel_frames_required false
         note "Connected spaces (connected_space declarations) define portals in the hub walls. Each portal can be a tunnel entrance to another world_declaration. Used when the semantic scene includes travel between connected environments." ]

  node [ id 5  kind "GeometryType"  name "exterior"
         description "Fully open environment. Ground plane only. Horizon line. Sky. No enclosing walls."
         surfaces_required "floor ambient"
         tunnel_frames_required false ]

  # ==========================================================
  # NODE TYPES — projection modes
  # ==========================================================

  node [ id 10  kind "ProjectionMode"  name "perspective_2_5d"
         description "2.5D perspective: world geometry is projected onto a flat SVG plane using a declared vanishing point. Correct for corridor, room, and exterior scenes. Supports depth cues (scale, overlap, blur) but not free-camera rotation."
         note "All perspective geometry is computed by GENERATE_GEOMETRY from the VP and world dimensions. The projection is a one-point perspective (single VP) for corridors; two-point perspective (two VPs) can be declared for room corners but is not required for the first vertical slice."
         status "active" ]

  node [ id 11  kind "ProjectionMode"  name "flat"
         description "No perspective. All geometry is flat (screen-space rectangles and polygons). Used for side-scroll, top-down, and 2D comic-style worlds."
         note "environment_scroll with flat projection creates a side-scroller: background layers translate at different rates (parallax). No VP needed."
         status "active" ]

  node [ id 12  kind "ProjectionMode"  name "isometric"
         description "Isometric projection: world grid rendered at 30° angles. No VP. Depth conveyed by Y position (higher Y = further away)."
         status "declared"
         note "Declared but not established for the first vertical slice. Isometric would enable top-down strategy game modes." ]

  node [ id 13  kind "ProjectionMode"  name "full_3d"
         description "Full spatial 3D projection requiring a depth buffer and vertex pipeline. Free camera rotation. Not achievable in pure SVG."
         status "not_established"
         precondition "WebGL render target must be established; renderVectorBind must migrate to a GLSL uniform; entity templates must grow vertex geometry. This is the Three.js threshold." ]

  # ==========================================================
  # NODE TYPES — motion models
  # ==========================================================

  node [ id 20  kind "MotionModel"  name "environment_scroll"
         description "Subject stationary at screen anchor. World geometry moves around subject. Creates illusion of forward motion without translating the entity."
         entity_animation "idle only (bob, vibration, wheel rotation)"
         world_animation "tunnel frames expand from VP; road scrolls toward viewer; side walls translate outward; ceiling lights scroll"
         use_for "vehicle riding, running, corridor traversal, any scene where the camera stays behind the subject"
         note "The image sent by the user shows this exact model: robot at center screen, tunnel rushing past. The robot does not translate — the world moves. This is the core animation primitive for the cyber_tunnel world." ]

  node [ id 21  kind "MotionModel"  name "character_move"
         description "Subject translates through world-space positions. World geometry is static."
         entity_animation "walk/run keyframes from timeline_grammar; entity_track drives X/Y translation"
         world_animation "none — world geometry is a static background"
         use_for "room traversal, pick_up, enter verb from scene-grammar (the robot entering the laboratory)" ]

  node [ id 22  kind "MotionModel"  name "camera_move"
         description "Subject and world static. Camera position changes (dolly, pan, zoom)."
         entity_animation "none"
         world_animation "VP shifts; all perspective geometry recomputes from new VP; parallax layers at different rates"
         use_for "establishing shots, panning to reveal a space, zoom-in on an entity" ]

  node [ id 23  kind "MotionModel"  name "static"
         description "No world motion. Camera fixed. Used for dialogue, cutscenes, single-panel composition."
         entity_animation "idle only"
         world_animation "none"
         use_for "talking scenes, game_scene initial state, storyboard output" ]

  # ==========================================================
  # NODE TYPES — camera modes
  # ==========================================================

  node [ id 30  kind "CameraMode"  name "third_person"
         description "Camera follows behind and above the subject. Subject is visible in full or three-quarters. The canonical camera for the motorcycle tunnel scene."
         vp_position "above-center (0.5, 0.35 for tunnel) — camera looks slightly down at subject" ]

  node [ id 31  kind "CameraMode"  name "first_person"
         description "Camera at subject head position. Subject body not visible (or only hands). Tunnel walls surround the viewport directly."
         vp_position "dead center (0.5, 0.5) or slightly above (0.5, 0.45)" ]

  node [ id 32  kind "CameraMode"  name "top_down"
         description "Camera directly above. World geometry is flat. No perspective distortion."
         vp_position "not applicable — flat projection" ]

  node [ id 33  kind "CameraMode"  name "side_scroll"
         description "Camera looks left or right along the motion axis. World scrolls horizontally. Classic 2D platformer camera."
         vp_position "center-right (0.6, 0.5) for forward scroll" ]

  node [ id 34  kind "CameraMode"  name "fixed"
         description "Camera does not follow any entity. Used for static scenes and room interiors."
         vp_position "declared explicitly in camera_declaration.vp" ]

  # ==========================================================
  # NODE TYPES — surface roles
  # ==========================================================

  node [ id 40  kind "SurfaceRole"  name "floor"
         description "Ground surface under the subject. In perspective_2_5d: a trapezoid converging at VP." ]
  node [ id 41  kind "SurfaceRole"  name "ceiling"
         description "Surface above. In perspective_2_5d: upper trapezoid." ]
  node [ id 42  kind "SurfaceRole"  name "left_wall"
         description "Left boundary. In perspective_2_5d: left trapezoid converging at VP." ]
  node [ id 43  kind "SurfaceRole"  name "right_wall"
         description "Right boundary. Mirror of left_wall." ]
  node [ id 44  kind "SurfaceRole"  name "back_wall"
         description "Far wall at the VP depth. In corridors: not needed (tunnel goes to infinity). In rooms: visible far wall." ]
  node [ id 45  kind "SurfaceRole"  name "ambient"
         description "Background gradient / sky. No perspective geometry. Full-scene rect behind all other surfaces." ]

  # ==========================================================
  # WORLD TEMPLATE — cyber_tunnel (the reference scene from the image)
  # ==========================================================

  node [ id 100  kind "WorldTemplate"  name "world:cyber_tunnel-v1"
         world_id "cyber_tunnel"
         geometry_type "corridor"
         projection "perspective_2_5d"
         motion_model "environment_scroll"
         camera_mode "third_person"
         speed 1.0

         # --- Vanishing point ---
         vp_x_norm 0.5
         vp_y_norm 0.35
         vp_px_x 320
         vp_px_y 126
         note "VP at (320, 126) in a 640×360 scene. Slightly above center, dead horizontal center. Robot head appears at approximately (320, 230) — well below VP."

         # --- Camera ---
         camera_follow "robot_001"
         camera_offset_x 0.0
         camera_offset_y 0.37

         # --- World anchors ---
         anchor_road_center_x 0.5   anchor_road_center_y 0.72   anchor_road_center_z 0.0
         anchor_road_left_x   0.3   anchor_road_left_y   0.72   anchor_road_left_z   0.0
         anchor_road_right_x  0.7   anchor_road_right_y  0.72   anchor_road_right_z  0.0
         anchor_note "road_center is the entity foot anchor. The robot_on_motorcycle entity's feet position maps to anchor_road_center. Screen position (320, 259) at 640×360 — lower third, horizontally centered."

         # --- Tunnel frames ---
         tunnel_frame_count 7
         tunnel_frame_shape_type "octagon"
         tunnel_frame_chamfer_norm 0.08
         tunnel_frame_scroll_rate 0.009
         tunnel_frame_min_scale 0.015
         tunnel_frame_fade_start 0.78
         tunnel_frame_fade_end 1.0
         tunnel_frame_stroke_color "#ff8c00"
         tunnel_frame_stroke_width_px 2.5
         tunnel_frame_phase_distribution "even"
         tunnel_frame_note "7 frames at phase offsets [0, 0.143, 0.286, 0.429, 0.571, 0.714, 0.857]. Each frame advances phase by 0.009/tick at 60fps — full cycle every ~111 ticks ≈ 1.85s. Visible from scale=0.015 (3×4px at VP) to scale=1.0 (full viewport). Fades out from phase=0.78 to 1.0."

         # Tunnel frame polygon computation (for the renderer):
         # At phase p and VP=(vp_x, vp_y) in normalized coords:
         #   scale = max(min_scale, p)
         #   W = scene_width * scale
         #   H = scene_height * scale
         #   cx = vp_x * scene_width  (320)
         #   cy = vp_y * scene_height (126)
         #   frame_left   = cx - W/2
         #   frame_right  = cx + W/2
         #   frame_top    = cy - H * vp_y       (VP is at 35% from top → top of frame is 35% of H above VP)
         #   frame_bottom = cy + H * (1-vp_y)   (bottom is 65% of H below VP)
         #   chamfer      = chamfer_norm * min(W, H)
         #   octagon_points (8 vertices, clockwise from top-left):
         #     (frame_left+chamfer,  frame_top)
         #     (frame_right-chamfer, frame_top)
         #     (frame_right,         frame_top+chamfer)
         #     (frame_right,         frame_bottom-chamfer)
         #     (frame_right-chamfer, frame_bottom)
         #     (frame_left+chamfer,  frame_bottom)
         #     (frame_left,          frame_bottom-chamfer)
         #     (frame_left,          frame_top+chamfer)
         #   opacity = p < fade_start ? 1.0 : 1.0 - (p - fade_start) / (fade_end - fade_start)

         # --- Road surface ---
         surface_floor_material_inline_fill "#1a1a2a"
         surface_floor_shape "perspective_trapezoid"
         surface_floor_near_y_norm 1.0
         surface_floor_far_y_norm 0.35
         surface_floor_note "Trapezoid: near edge is full viewport width at y=360; far edge converges to VP width at y=126. Polygon points: (0, 360), (640, 360), (vp_right, 126), (vp_left, 126) where vp_left/right are ±10px from VP at the far end."

         # Road stripes — yellow center dashes
         road_stripe_yellow_count 6
         road_stripe_yellow_color "#e6b800"
         road_stripe_yellow_width_px 4
         road_stripe_yellow_initial_offsets "0 60 120 180 240 300"
         road_stripe_yellow_scroll_rate_px 6.0
         road_stripe_yellow_loop_at_px 360
         road_stripe_yellow_note "6 yellow dashes staggered 60px apart. Each scrolls at 6px/frame, resetting when y_offset > 360. Dashes are scaled in width by perspective_scale(y_px): narrower near VP, wider near viewer. Width at y: stripe_width * (y - vp_y_px) / (scene_height - vp_y_px)."

         # Road stripes — white outer lanes
         road_stripe_white_left_x_norm  0.22
         road_stripe_white_right_x_norm 0.78
         road_stripe_white_color "#e8e8e8"
         road_stripe_white_note "Solid lines (not dashed). Same Y-scroll behavior as yellow. Perspective-converge toward VP at top."

         # --- Ceiling surface ---
         surface_ceiling_material_inline_fill "#111120"
         surface_ceiling_shape "perspective_trapezoid"
         surface_ceiling_note "Upper trapezoid mirror of floor. Near edge at y=0, far edge converges toward VP."

         # Ceiling neon strips
         ceiling_light_count 4
         ceiling_light_color "#00ccff"
         ceiling_light_opacity 0.7
         ceiling_light_scroll_rate_px 5.0
         ceiling_light_note "Horizontal glowing strips that scroll toward viewer along Y axis. Each strip is a rect with feGaussianBlur(stdDeviation=3) for the glow effect."

         # --- Left wall ---
         surface_left_wall_shape "perspective_trapezoid"
         surface_left_wall_fill "#0d1225"
         surface_left_wall_motion_axis "x"
         surface_left_wall_rate_multiplier 1.4
         surface_left_wall_note "Left wall moves leftward as world scrolls. Panels on left wall also translate leftward, creating the sensation of passing the tunnel wall. Motion blur applied: feGaussianBlur(stdDeviation={speed*2}, direction=horizontal) on a feBlend layer over the wall."

         # Left wall neon panels (the colorful display panels from the image)
         left_panel_count 4
         left_panel_colors "#ff6b35 #38bdf8 #a855f7 #22c55e"
         left_panel_note "4 neon panels (rectangular rects with glow filter) staggered along the left wall, scrolling leftward at 1.4× base speed. Each panel is perspective-scaled based on its Y position on the wall."

         # --- Right wall (mirror of left) ---
         surface_right_wall_motion_axis "x"
         surface_right_wall_rate_multiplier 1.4
         surface_right_wall_note "Mirror of left_wall. Panels translate rightward."

         # --- Motion blur overlay ---
         motion_blur_filter_id "cyber-tunnel-motion-blur"
         motion_blur_note "feGaussianBlur(stdDeviation=0 0 at speed=0, stdDeviation=8 0 at speed=1.0 — horizontal blur only on side wall panels). Applied to side wall panel groups only. NOT applied to robot/motorcycle entities (they remain sharp). NOT applied to tunnel frames (they are sharp bright lines). This recreates the motion blur visible in the reference image on the side elements."
  ]

  # ==========================================================
  # CONSTRAINTS
  # ==========================================================

  constraint [
    name "world_does_not_own_entity_ids"
    predicate "world_declaration_no_entity_id_field"
    arity 1
    scope "world_declaration"
    note "world_declaration must not declare entity_ids. Entities belong to scene_declaration. The world provides anchor points that scene_entities reference by name. If a world_declaration contains an entity_id field, it has overstepped its boundary and must be refactored — the entity belongs in scene_grammar.gml."
    authority "declaration_only"
  ]

  constraint [
    name "environment_scroll_entity_at_anchor"
    predicate "entity_screen_position_equals_anchor"
    arity 1
    scope "world_declaration"
    note "When motion_model=environment_scroll, the follow_entity's screen position must match the named anchor position (world_anchor.screen_x_norm, screen_y_norm). The entity does NOT translate in screen space. The anchor is fixed. The world moves. If the entity's entity_track in timeline_declaration declares non-zero X/Y translation, those values are IGNORED during environment_scroll motion — the entity position is locked to the anchor."
    authority "render_only"
  ]

  constraint [
    name "tunnel_frames_require_vp"
    predicate "tunnel_frame_spec_has_vp"
    arity 1
    scope "tunnel_frame_spec"
    note "tunnel_frame_spec must declare vp. The VP is required to compute the perspective scale of each frame. Without VP, GENERATE_GEOMETRY cannot compute the octagon vertex positions at each phase. The vp in tunnel_frame_spec must match camera_declaration.vp — the VP is a shared property of the camera projection, not an independent parameter."
    authority "declaration_only"
  ]

  constraint [
    name "motion_blur_on_side_elements_only"
    predicate "motion_blur_excludes_entity_layer"
    arity 1
    scope "world_declaration"
    note "Motion blur effects (feGaussianBlur on world geometry) must NOT be applied to the entity layer. Entities remain sharp in environment_scroll motion — the subject is the visual anchor; blurring it destroys the illusion. The motion blur filter is applied only to side wall panel groups within the world layer. The entity layer has no blur filter. This constraint is verifiable at DOM construction time."
    authority "render_only"
  ]

  constraint [
    name "full_3d_not_established"
    predicate "projection_mode_ne_full_3d"
    arity 1
    scope "world_declaration"
    note "world_declaration must not declare projection=full_3d. This projection mode is declared but not established. Attempting to use it would require WebGL render target, vertex geometry in entity templates, and migration of renderVectorBind to GLSL uniforms — none of which are authorized by the current five-contract stack. Use perspective_2_5d instead. When the Three.js threshold conditions are met (from vector-bind.gml), this constraint may be relaxed."
    authority "declaration_only"
  ]

  constraint [
    name "road_scroll_elements_cycle_not_extend"
    predicate "scroll_loop_at_px_declared"
    arity 1
    scope "surface_declaration"
    note "Every surface_declaration with motion_binding.axis='y' and scroll elements must declare loop_at_px. When a scroll element's offset exceeds loop_at_px, it resets to 0 (cycling). This is what enables infinite apparent motion with a fixed number of SVG elements — the renderer does not create new elements. If loop_at_px is absent, the renderer would need to spawn elements indefinitely, which is prohibited."
    authority "render_only"
  ]

  # ==========================================================
  # OPERATORS
  # ==========================================================

  operator [
    name "COMPILE_WORLD"
    signature "world_declaration → world_geometry_set"
    authority "declaration_only"
    note "Validates the world_declaration against all constraints. Resolves all material_inline fields. Computes initial polygon points for all surfaces at t=0 using GENERATE_GEOMETRY. Computes initial tunnel frame polygon points at each phase offset. Returns world_geometry_set: { surfaces[], tunnel_frames[], scroll_elements[], anchors{} }. COMPILE_WORLD runs at scene initialization time, not per frame."
  ]

  operator [
    name "GENERATE_GEOMETRY"
    signature "geometry_spec + camera_declaration + scene_dimensions → polygon_set"
    authority "declaration_only"
    note "Computes SVG polygon points for each surface from the world-space dimensions and camera projection. For corridor geometry with perspective_2_5d: projects each surface corner through the VP onto screen space. For tunnel frames: computes octagon vertex positions at scale=1.0 (the per-frame phase scaling is applied by ADVANCE_WORLD_MOTION, not here). Returns polygon_set: { floor_polygon, ceiling_polygon, left_wall_polygon, right_wall_polygon, tunnel_frame_template_polygon }."
  ]

  operator [
    name "ADVANCE_WORLD_MOTION"
    signature "world_geometry_set + motion_declaration + delta_t → DOM_mutations"
    authority "render_only"
    note "Called every requestAnimationFrame tick (Loop B). Steps: 1) advance each tunnel frame phase by scroll_rate * speed; 2) recompute each frame's scale = max(min_scale, phase), opacity = fade curve, polygon points = template_polygon scaled from VP; 3) advance each scroll_element's offset by rate_multiplier * speed * delta_t; 4) reset any scroll_element that exceeds loop_at_px; 5) update motion blur stdDeviation based on current speed; 6) write DOM mutations. This is the only operator in render_only authority that mutates world layer elements."
  ]

  operator [
    name "PROJECT_ENTITY"
    signature "scene_entity + world_anchor + camera_declaration → screen_position"
    authority "render_only"
    note "Converts an entity's world anchor into a screen position. For environment_scroll: returns the fixed anchor screen_x_norm * scene_width, screen_y_norm * scene_height — no motion applied. For character_move: adds the entity's current translation from INTERPOLATE(entity_track, t_ms). For camera_move: applies the inverse of the camera translation to all entity positions. The result is the entity's SVG transform attribute value."
  ]

  operator [
    name "CONNECT_WORLDS"
    signature "connected_space → portal_geometry"
    authority "declaration_only"
    note "Generates portal geometry for a connected_space declaration. A portal is an opening in a wall surface (a cutout in the wall polygon) that visually leads to another world. The far side of the portal shows the connected world's tunnel_frame or geometry at minimum scale. Used for hub geometry connecting multiple corridors."
  ]

  # ==========================================================
  # WORKED EXAMPLE — robot_motorcycle_tunnel
  # ==========================================================

  note "WORLD — robot_motorcycle_tunnel (uses world:cyber_tunnel-v1)"
  note ""
  note "Scene entities (from scene_grammar):"
  note "  robot_001: entity_class=character.robot, position_anchor='road_center'"
  note "  motorcycle_001: entity_class=vehicle.motorcycle, position_anchor='road_center'"
  note "  → Both entities share the road_center anchor: screen (320, 259)"
  note "  → motorcycle sits at anchor; robot_001 sits ON motorcycle (y offset -120 from motorcycle top)"
  note ""
  note "World layers (bottom to top):"
  note "  1. cyber_tunnel-layer (world_layer_id) — world geometry:"
  note "       ambient background rect (fill=#0a0a1a)"
  note "       floor trapezoid + road stripes (yellow dashes + white outer lines)"
  note "       left_wall trapezoid + neon panels (motion blur at speed=1.0: stdDeviation=8)"
  note "       right_wall trapezoid + neon panels (mirror)"
  note "       ceiling trapezoid + neon strips"
  note "       7 tunnel frame octagons (phases 0.0–0.857, stroke=#ff8c00)"
  note "  2. entity layer — scene entities:"
  note "       motorcycle_001 (SVG template: template:motorcycle-v1, to be added to asset-registry)"
  note "       robot_001 (SVG template: template:robot-silhouette-v1 or new riding variant)"
  note "       Both stationary at (320, 259); robot idle bob only"
  note "  3. semantic-overlay — #vb-delta-ring, #vb-branch-* (from viewer/index.html)"
  note "  4. compositor filter — #robot-tunnel-compositor (scene-output.gml)"
  note ""
  note "ADVANCE_WORLD_MOTION tick (at 60fps, speed=1.0):"
  note "  tunnel_frames: each phase += 0.009 → 7 octagons update polygon points"
  note "  road_yellow_stripes: each offset += 6.0px, reset at 360px"
  note "  road_white_stripes: each offset += 6.0px, reset"
  note "  ceiling_lights: each Y offset += 5.0px, reset at 360px"
  note "  left_panels: each X offset -= 8.4px (rate=1.4×), reset at -panel_width"
  note "  right_panels: each X offset += 8.4px, reset at scene_width"
  note "  motion_blur: stdDeviation = 8.0 * speed (constant at speed=1.0)"
  note ""
  note "ENTITY IDLE ANIMATION (robot_001, while in environment_scroll):"
  note "  idle bob: translateY = sin(t * 0.004) * 3   (3px vertical oscillation, ~1.57s period)"
  note "  motorcycle vibration: translateX = sin(t * 0.12) * 1.2  (subtle handlebar vibration)"
  note "  wheel rotation: rotate += 4.5deg/frame on wheel_circle elements"
  note "  — none of these change the entity's anchor position —"
  note "  — they are offsets applied to the entity group, not anchor translations —"
]
