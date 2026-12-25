graph [
  schema "gml-registry/1"
  graph_id "registry/gml-motorcycle-v1"
  extension [ schema_id "kuhul.scene.asset-registry/1" owner "kuhul.scene" ]

  note "Addendum to asset-registry.gml — adds template:motorcycle-v1."
  note "Reference implementation: viewer/tunnel.html (motorcycle_001 group)."

  # ==========================================================
  # template:motorcycle-v1 — rear third-person view
  # ==========================================================

  node [ id 110  kind "ProcedureTemplate"  name "template:motorcycle-v1"
         entity_class "vehicle.motorcycle"
         perspective "rear_third_person"
         status "OPEN"

         # Coordinate system:
         #   Origin (0,0): rear wheel center at road surface level.
         #   Y increases upward in semantic space (downward in SVG screen space).
         #   The motorcycle_001 group is placed at world_anchor screen position.
         #   entity_scale = 1.0 at world_anchor.world_z_norm = 0.0 (foreground).

         bbox_x -56  bbox_y -124  bbox_width 112  bbox_height 124
         anchor_description "Rear wheel center at road surface. Robot attachment point: (0, -120)."

         robot_attachment_x 0
         robot_attachment_y -120
         robot_attachment_note "Robot entity feet (y=0 in robot template space) map to motorcycle y=-120. The seat surface is at y=-108; the robot sits with legs spread laterally around the seat."

         # ── Elements (SVG, screen-space coordinates) ──

         element_01 [ kind "circle"  id "moto-wheel-outer"
                      cx 0  cy 0  r 40
                      fill "#161620"  stroke "#252535"  stroke-width 3
                      note "Rear wheel outer rim." ]

         element_02 [ kind "circle"  id "moto-wheel-tread"
                      cx 0  cy 0  r 33
                      fill "none"  stroke "#202030"  stroke-width 1.5
                      note "Tread ring." ]

         element_03 [ kind "g"  id "moto-spokes"
                      stroke "#2e2e40"  stroke-width 1.8  stroke-linecap "round"
                      note "Four spoke lines. Animated: rotate(wheel_angle) per frame."
                      children [
                        "line(0,-32,0,32)"
                        "line(-32,0,32,0)"
                        "line(-23,-23,23,23)"
                        "line(23,-23,-23,23)"
                      ] ]

         element_04 [ kind "circle"  id "moto-hub"
                      cx 0  cy 0  r 6
                      fill "#484858"
                      note "Wheel hub." ]

         element_05 [ kind "rect"  id "moto-rear-light"
                      x -32  y -52  width 64  height 10  rx 3
                      fill "#ff1a1a"
                      filter "glow-red"
                      note "Rear light bar — the defining visual of this template. Applies glow-red filter." ]

         element_06 [ kind "path"  id "moto-fairing-body"
                      d "M-32,-52 L32,-52 L36,-92 L26,-108 L-26,-108 L-36,-92 Z"
                      fill "#1c1c2c"  stroke "#252535"  stroke-width 1.5
                      note "Main rear fairing. The primary body mass of the motorcycle." ]

         element_07 [ kind "path"  id "moto-fairing-left"
                      d "M-32,-52 L-48,-80 L-40,-108 L-24,-108 L-18,-78 Z"
                      fill "#161624"  stroke "#202030"  stroke-width 1
                      note "Left side fairing, perspective-angled." ]

         element_08 [ kind "path"  id "moto-fairing-right"
                      d "M32,-52 L48,-80 L40,-108 L24,-108 L18,-78 Z"
                      fill "#161624"  stroke "#202030"  stroke-width 1 ]

         element_09 [ kind "rect"  id "moto-exhaust-left"
                      x -56  y -86  width 11  height 42  rx 3
                      fill "#383848" ]

         element_10 [ kind "rect"  id "moto-exhaust-right"
                      x 45   y -86  width 11  height 42  rx 3
                      fill "#383848" ]

         element_11 [ kind "rect"  id "moto-chassis-light"
                      x -8  y -84  width 16  height 4  rx 2
                      fill "#00ccff"  filter "glow-cyan"
                      note "Blue chassis accent strip — KUHUL semantic color (context channel B)." ]

         element_12 [ kind "path"  id "moto-seat"
                      d "M-22,-108 Q0,-118 22,-108 L20,-120 Q0,-124 -20,-120 Z"
                      fill "#121220"  stroke "#202030"  stroke-width 1
                      note "Seat platform. The robot entity is positioned immediately above this." ]

         # ── State overrides ──

         state_default [ note "Red rear light bar. Standard chassis light (#00ccff)." ]

         state_accelerating [
           element_id "moto-chassis-light"
           fill "#7dffb2"
           note "Chassis light shifts to green (proposed mechanism color) at high speed."
           element_id "moto-rear-light"
           fill "#ff4040"
           filter_stdDeviation 8
           note "Rear light brighter at speed."
         ]

         state_stopped [
           element_id "moto-rear-light"
           fill "#cc0000"
           filter_stdDeviation 3
           note "Brake light — rear light dims to dark red."
         ]

         # ── Animations (per-frame, render_only) ──

         animation_wheel_rotation [
           target "moto-spokes"
           property "transform"
           formula "rotate(world.wheelAngle)"
           note "Spokes rotate by world.wheelAngle which advances world.speed * 4.4 per frame."
         ]

         animation_entity_idle [
           target "motorcycle_001"  # the parent group
           property "transform"
           formula "translate(anchor.x + vibX, anchor.y + idleY)"
           where "idleY = sin(world.idleTime * 2.5) * 2.4"
           where "vibX  = sin(world.idleTime * 9.8) * (0.5 + world.speed)"
           note "Applied to the entire motorcycle+robot composite group. The entity stays at the world anchor; vibration is applied as a small offset on top."
         ]

         # ── Persistent identity binding ──

         persistent_identity true
         asset_locked_after_first_generation true
         entity_id_note "entity_id=motorcycle_001 is the stable anchor for this asset across all output modes. The same SVG group structure persists whether the output mode is animated_comic, reel, game_scene, or tunnel world. Switching output mode does not re-instantiate the motorcycle SVG."
  ]

  # ==========================================================
  # Tunnel-specific entity combination
  # ==========================================================

  node [ id 200  kind "EntityCombination"  name "robot_on_motorcycle"
         description "robot_001 (template:robot-silhouette-v1 riding variant) seated on motorcycle_001 (template:motorcycle-v1). The robot group is a child of the motorcycle group, offset by robot_attachment_y."
         entity_ids ["robot_001", "motorcycle_001"]
         world_anchor "road_center"
         motion_model "environment_scroll"
         composite_transform "motorcycle_001.translate(anchor) → robot_001.translate(0, -120)"
         note "In the render DOM: <g id='motorcycle_001' transform='translate(320,259)'> contains <g id='robot_001' transform='translate(0,-120)'>. The motorcycle group is at the world anchor; the robot is offset upward by the seat height. Both entities share a single RAF loop update (the idle animation is applied to the motorcycle_001 group, so both entities move as one)."
  ]
]
