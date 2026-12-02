---
name: godot-mcp-workflow
description: Operational runbook and tool catalog for all 4 installed Godot 4.7.2 .NET MCP servers (332 tools) powering Kami no Kuni 4K.
---

# Godot 4.7.2 MCP Workflow & Tool Catalog

## Connected MCP Servers (`.mcp.json` & Global Antigravity Config)

1. **`godot-mcp`** (`C:\Tools\godot-mcps\coding-solo-godot-mcp`, **14 tools**)
   - Fast headless/external CLI control without opening the editor: `get_godot_version`, `get_project_info`, `launch_editor`, `run_project`, `stop_project`, `get_debug_output`, `create_scene`, `add_node`, `save_scene`, `update_project_uids`.
2. **`godot-mcp-ultimate`** (`C:\Tools\godot-mcps\tugcan-godot-mcp`, **159 tools**)
   - Full Godot 4.7 + C#/.NET powerhouse: scene/resource/shader/theme CRUD, `create_csharp_script`, `validate_scripts`, `import_project_assets`, `export_project`, plus live runtime control (`game_screenshot`, `game_performance`, `game_animation_tree`, `game_bone_pose`, `game_skeleton_ik`, `game_set_shader_param`, `game_set_particles`, `game_environment`, `game_ui_*`, `game_eval`).
3. **`godot-gopeak`** (`C:\Tools\godot-mcps\gopeak-godot-mcp`, **112 tools**, `full` profile)
   - Engine intelligence & debugging: ClassDB (`query-classes`, `query-class-info`, `inspect-inheritance`), GDScript LSP (`lsp-get-diagnostics`, `lsp-get-symbols`, `lsp-get-hover`), DAP debugger (`dap-get-output`, `dap-get-stack-trace`), project visualizer (`map-project`), and live runtime inspection (`inspect-runtime-tree`, `capture-screenshot`, `capture-viewport`) via `addons/godot_mcp_editor` (WS `6505`) & `addons/godot_mcp_runtime` (TCP `7777`).
4. **`godot-ai`** (`C:\Tools\godot-mcps\godot-ai`, **47 compound tools / 120+ ops**)
   - Compound editor/authoring workflows (`ui_manage`, `theme_manage`, `animation_create`, `animation_manage`, `material_manage`, `particle_manage`, `camera_manage`, `audio_manage`, `batch_execute`, `editor_screenshot`, `test_run`) via `addons/godot_ai` (HTTP `8000` / WS `9500`).

## Recommended Multi-Agent MCP Workflows
- **UI Redesign Pass (`@godot-ukiyo-ui-artist`):** Query Godot 4.7 Control/Theme properties via `godot-gopeak.query-class-info` -> edit `scripts/ui/` -> validate via `godot-gopeak.lsp-get-diagnostics` -> capture live 1080p/4K frame via `godot-mcp-ultimate.game_screenshot` or `--screenshot=...`.
- **Animation & Rig Pass (`@godot-anim-rig-master`):** Inspect AnimationPlayer/Skeleton3D/SpringBoneSimulator3D runtime state via `godot-mcp-ultimate.game_bone_pose` & `game_animation_tree` -> verify all 24 animation states and combat hit-stop -> capture action frames.
- **Shader & VFX Pass (`@godot-vfx-shader-wizard`):** Tune uniforms live with `godot-mcp-ultimate.game_set_shader_param` / `game_environment` -> profile via `godot-mcp-ultimate.game_performance` (`GpuMs <= 16ms`, `DrawCalls <= 1200`).
- **Release Export (`@godot-mcp-director`):** Run `dotnet build -c ExportRelease` -> `godot-mcp-ultimate.import_project_assets` -> `godot-mcp-ultimate.export_project` -> standalone `.exe` launch verification.
