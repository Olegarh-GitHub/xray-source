$modelname "olr/weapons/wpn_ak74_hud.mdl"
$cdmaterials "models/olr/weapons/"
$surfaceprop "metal"
$contents "solid"
$model "wpn_ak74_hud" "body.smd"
$bodygroup "scope"
{
    blank
    studio "scope.smd"
}
$bodygroup "silencer"
{
    blank
    studio "silencer.smd"
}
$bodygroup "launcher"
{
    blank
    studio "launcher.smd"
}
$bodygroup "grenade"
{
    blank
    studio "grenade.smd"
}
$sequence draw_grenade_mode "anim_draw_grenade_mode.smd" fps 30
$sequence draw_w_gl "anim_draw_w_gl.smd" fps 30
$sequence draw_wo_gl "anim_draw_wo_gl.smd" fps 30
$sequence holster_grenade_mode "anim_holster_grenade_mode.smd" fps 30
$sequence holster_w_gl "anim_holster_w_gl.smd" fps 30
$sequence holster_wo_gl "anim_holster_wo_gl.smd" fps 30
$sequence idle "anim_idle.smd" fps 30 loop
$sequence idle_aim "anim_idle_aim.smd" fps 30 loop
$sequence idle_g "anim_idle_g.smd" fps 30 loop
$sequence idle_g_aim "anim_idle_g_aim.smd" fps 30 loop
$sequence idle_grenade "anim_idle_grenade.smd" fps 30 loop
$sequence idle_sprint "anim_idle_sprint.smd" fps 30 loop
$sequence idle_w_gl "anim_idle_w_gl.smd" fps 30 loop
$sequence idle_w_gl_aim "anim_idle_w_gl_aim.smd" fps 30 loop
$sequence raskachka "anim_raskachka.smd" fps 30 loop
$sequence raskachka_g "anim_raskachka_g.smd" fps 30 loop
$sequence raskachka_w_gl "anim_raskachka_w_gl.smd" fps 30 loop
$sequence raskachka_walk "anim_raskachka_walk.smd" fps 30 loop
$sequence raskachka_walk_g "anim_raskachka_walk_g.smd" fps 30 loop
$sequence raskachka_walk_w_gl "anim_raskachka_walk_w_gl.smd" fps 30 loop
$sequence reload "anim_reload.smd" fps 30
$sequence reload_grenade "anim_reload_grenade.smd" fps 30
$sequence reload_w_gl "anim_reload_w_gl.smd" fps 30
$sequence shoot "anim_shoot.smd" fps 30
$sequence shoot_grenade "anim_shoot_grenade.smd" fps 30
$sequence shoot_w_gl "anim_shoot_w_gl.smd" fps 30
$sequence switch_grenade "anim_switch_grenade.smd" fps 30
$sequence switch_grenade_off "anim_switch_grenade_off.smd" fps 30
