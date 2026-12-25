graph [
  schema "gml-registry/1"
  graph_id "registry/gml-surface-wall-left"
  extension [ schema_id "kuhul.world.surface/1" owner "kuhul.world" ]

  requires [ schema_id "kuhul.world.projection/1"
             reason "Projection formulas Lx(z), Ty(z), WallH(z) define this surface's screen mapping." ]

  # LEFT WALL SURFACE
  #
  # This surface declares what the left tunnel wall looks like, independent of
  # how the renderer projects it. The renderer reads world.distance and projects
  # each tile slot using the shared Lx/Ty/WallH formulas from projection.gml.
  #
  # The wall occupies screen space to the LEFT of the road left edge:
  #   Right boundary: Lx(z) = 295 - 195*z
  #   Left boundary:  Lx(z) * (1 - panel_width_norm)
  #   Vertical span:  Ty(z) to By(z)

  field [ name "surface_id"      value "wall-left" ]
  field [ name "motion_source"   value "world.distance"
          note "INVARIANT: This surface does not maintain its own motion counter. It reads world.distance exclusively." ]
  field [ name "tile_slots"      value 8   note "Number of tile slots to maintain in the renderer." ]
  field [ name "tile_period"     value 1.0 note "Matches TILE_DEPTH in projection.gml. One full depth cycle per world unit." ]
  field [ name "panel_width_norm" value 0.72
          note "Panel occupies 72% of available wall width at any depth. Remaining 28% is structural recess." ]

  # ==========================================================
  # MATERIAL
  # ==========================================================

  node [ id 1  kind "Material"  name "industrial-metal"
         base_fill       "#0e1120"
         panel_fill      "#111428"
         seam_color      "#0a0c18"
         rivet_fill      "#2a2c3c"
         neon_color      "#ff7700"
         neon_glow_color "#ff9900"
         note "Neon accent color matches the tunnel frame amber (#ff8c00 in world-grammar). The wall neon strip is a reflection of the structural frame light." ]

  # ==========================================================
  # VECTOR MAP — per-tile element layout
  # ==========================================================
  #
  # The tile bounding box in screen space at depth z:
  #   x     = Lx(z) * (1 - panel_width_norm)       # panel left edge
  #   y     = Ty(z) + v_top * WallH(z)              # panel top
  #   w     = Lx(z) * panel_width_norm              # panel width
  #   h     = WallH(z) * panel_height_norm           # panel height
  #
  # All sub-elements are fractional positions within (x, y, w, h).
  # All sizes scale by z (Z_TO_SCALE from projection.gml).

  field [ name "panel_height_norm"  value 0.36
          note "Panel height is 36% of wall height at that depth. 3 vertical panels fit per wall slot." ]

  # Vertical panel rows — each tile slot occupies one of these V positions
  field [ name "tile_v_positions"
          value "[0.14, 0.50, 0.37, 0.76, 0.22, 0.63, 0.44, 0.82]"
          note "V fraction (0=ceiling, 1=floor) for tile slots 0-7. Staggered for visual variety."
          constraint "max(v) ≤ 1 - panel_height_norm/2 = 1 - 0.18 = 0.82. Panels centered at v=0.88 would extend 6% below the floor line. Capped to 0.82. Renderer must also clamp pY + pH ≤ By(z)." ]

  node [ id 10  kind "VectorElement"  name "panel-background"
         element "rect"
         fill "material.panel_fill"
         stroke "material.seam_color"
         stroke_width_px 0.8
         bounds [ x 0.0  y 0.0  w 1.0  h 1.0 ]
         note "Full tile bounding box. The base metal panel." ]

  node [ id 11  kind "VectorElement"  name "horizontal-seam-upper"
         element "rect"
         fill "material.seam_color"
         bounds [ x 0.04  y 0.28  w 0.92  h_px 1.0
                  note "h_px: height is 1px × z (perspective scaling). Minimum 0.3px." ]
         note "Upper horizontal panel seam. Thin dark line suggesting metal plate joints." ]

  node [ id 12  kind "VectorElement"  name "horizontal-seam-lower"
         element "rect"
         fill "material.seam_color"
         bounds [ x 0.04  y 0.68  w 0.92  h_px 1.0 ]
         note "Lower horizontal panel seam. Two seams per panel (tri-section pattern)." ]

  node [ id 13  kind "VectorElement"  name "neon-accent-strip"
         element "rect"
         fill "material.neon_color"
         filter "blur(1.5*z)  color: material.neon_glow_color"
         bounds [ x 0.06  y 0.08  w 0.88  h_norm 0.045
                  note "h_norm: height is 4.5% of panel height. Very thin at depth. Minimum 0.5px." ]
         opacity_formula "min(1, z*2.0) * 0.75"
         note "Neon accent strip near top of panel. The strip is a reflection of the tunnel frame amber lighting." ]

  node [ id 14  kind "VectorElement"  name "rivet-top-left"
         element "circle"
         fill "material.rivet_fill"
         cx_norm 0.07  cy_norm 0.14
         r_px 1.5
         note "Corner rivet. All rivet sizes scale by z. Minimum r=0.4px." ]

  node [ id 15  kind "VectorElement"  name "rivet-top-right"
         element "circle"
         fill "material.rivet_fill"
         cx_norm 0.93  cy_norm 0.14
         r_px 1.5 ]

  node [ id 16  kind "VectorElement"  name "rivet-bottom-left"
         element "circle"
         fill "material.rivet_fill"
         cx_norm 0.07  cy_norm 0.86
         r_px 1.5 ]

  node [ id 17  kind "VectorElement"  name "rivet-bottom-right"
         element "circle"
         fill "material.rivet_fill"
         cx_norm 0.93  cy_norm 0.86
         r_px 1.5 ]

  # ==========================================================
  # STRUCTURAL CONVERGENCE LINES (static, not tiled)
  # ==========================================================
  #
  # 5 perspective lines radiating from VP along the wall, blending
  # with the wall fill at a low opacity. These are static (drawn once)
  # and do not scroll with world.distance.

  node [ id 20  kind "StaticElement"  name "left-wall-convergence-lines"
         element "lines"
         count 5
         from_point "VP (320, 126)"
         to_line "screen left edge x=0, spread across y=[0, 360]"
         stroke "#1a1c30"
         stroke_width 0.5
         opacity 0.7
         note "Static structure lines. They establish the wall's vanishing-point geometry before any tiles appear. The tiles slide in front of these lines." ]

  # ==========================================================
  # DEPTH FADE
  # ==========================================================

  field [ name "opacity_near_vp"  value 0.0
          note "Tiles become invisible at z=0 (VP). Fade-in formula: min(1, z*2.0) * 0.85" ]
  field [ name "opacity_at_viewer" value 0.85
          note "Tiles at full opacity at z=1." ]
  field [ name "fade_formula"  value "min(1, z * 2.0) * 0.85" ]

  # ==========================================================
  # RENDERER CONTRACT
  # ==========================================================
  #
  # The renderer must implement the following per-frame logic for this surface:
  #
  # for i in 0..tile_slots-1:
  #   z = (world.distance / tile_period + i / tile_slots) % 1.0
  #   tile = projectLeftWallTile(z, tile_v_positions[i], panel_width_norm, panel_height_norm)
  #   update elements: bg, seam1, seam2, neon, r0, r1, r2, r3
  #   opacity = fade_formula(z)
  #
  # projectLeftWallTile(z, v_center, pw, ph) → {x, y, w, h, opacity}:
  #   xRight = 295 - 195*z
  #   yCeil  = 126*(1-z)
  #   wallH  = 360*z
  #   yCenter = yCeil + v_center * wallH
  #   h = wallH * ph
  #   w = xRight * pw
  #   x = xRight * (1-pw)   = xRight - w
  #   y = yCenter - h/2

  operator [
    name "RENDER_LEFT_WALL"
    signature "world_distance → 8×(x,y,w,h,opacity,sub-elements)"
    authority "render_only"
    motion_source "world.distance"
    note "Implementation: viewer/tunnel.html. Each tile slot reads the shared world.distance and projects via the formulas above. The 8 tile slots are pre-allocated SVG elements (lwt-0..lwt-7)."
  ]
]
