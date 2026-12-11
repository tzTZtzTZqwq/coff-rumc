//Some debug variables. Uncomment in order to see the related debug messages. Helpful when testing out formulas.
//#ifdef TESTING
//	#define DEBUG_HIVELORD_ABILITIES
//#endif

// ***************************************
// *********** Recycle
// ***************************************
/datum/action/ability/activable/xeno/recycle
	name = "Recycle"
	desc = "我们拆解一名倒下的同类异形的尸体,以免陆战队员收割我们并肩作战的姐妹."
	action_icon_state = "recycle"
	action_icon = 'icons/Xeno/actions/drone.dmi'
	use_state_flags = ABILITY_USE_STAGGERED //can't use while staggered, defender fortified or crest down
	keybinding_signals = list(
		KEYBINDING_NORMAL = COMSIG_XENOABILITY_RECYCLE,
	)
	ability_cost = 750
	gamemode_flags = ABILITY_DISTRESS|ABILITY_CRASH

/datum/action/ability/activable/xeno/recycle/can_use_ability(atom/target, silent = FALSE, override_flags)
	. = ..()
	var/mob/living/carbon/xenomorph/victim = target
	if(!.)
		return FALSE
	if(!xeno_owner.Adjacent(victim))
		if(!silent)
			xeno_owner.balloon_alert(xeno_owner, "太远了")
		return FALSE
	if(xeno_owner.on_fire)
		if(!silent)
			xeno_owner.balloon_alert(xeno_owner, "燃烧时无法进行")
		return FALSE
	if(!isxeno(target))
		if(!silent)
			xeno_owner.balloon_alert(xeno_owner, "无法回收")
		return FALSE
	if(victim.stat != DEAD)
		if(!silent)
			xeno_owner.balloon_alert(xeno_owner, "姐妹还没死")
		return FALSE

/datum/action/ability/activable/xeno/recycle/use_ability(atom/target)
	var/mob/living/carbon/xenomorph/recycled_xeno = target
	xeno_owner.face_atom(recycled_xeno) //Face towards the target so we don't look silly
	xeno_owner.visible_message(span_warning("\The [xeno_owner] 开始拆解 \the [recycled_xeno] 的残骸."), \
	span_danger("我们慢慢拆解 \the [recycled_xeno] 的残骸!"), null, 20)
	if(!do_after(owner, 7 SECONDS, IGNORE_HELD_ITEM, recycled_xeno, BUSY_ICON_GENERIC, extra_checks = CALLBACK(src, PROC_REF(can_use_ability), target, TRUE, ABILITY_USE_BUSY)))
		return

	xeno_owner.record_recycle_points(recycled_xeno)

	recycled_xeno.gib()

	playsound(xeno_owner, 'sound/effects/alien/recycler.ogg', 40)
	xeno_owner.visible_message(span_xenowarning("\The [xeno_owner] 把异形的碎屑从爪子上刷掉."), \
	span_danger("我们把异形的碎屑从爪子上刷掉."), null, 20)
	return succeed_activate() //dew it

// ***************************************
// *********** Resin building
// ***************************************
/datum/action/ability/activable/xeno/secrete_resin/hivelord
	ability_cost = 100
	buildable_structures = list(
		/turf/closed/wall/resin/regenerating/thick,
		/turf/closed/wall/resin/regenerating/bulletproof,
		/turf/closed/wall/resin/regenerating/fireproof,
		/turf/closed/wall/resin/regenerating/hardy,
		/obj/alien/resin/sticky,
		/obj/structure/mineral_door/resin/thick,
		/obj/structure/bed/nest,
	)


// ***************************************
// *********** Resin walker
// ***************************************
/datum/action/ability/xeno_action/toggle_speed
	name = "Resin Walker"
	desc = "在树脂上移动更快."
	action_icon_state = "toggle_speed"
	action_icon = 'icons/Xeno/actions/hivelord.dmi'
	ability_cost = 50
	keybinding_signals = list(
		KEYBINDING_NORMAL = COMSIG_XENOABILITY_RESIN_WALKER,
	)
	use_state_flags = ABILITY_USE_LYING
	action_type = ACTION_TOGGLE
	var/speed_activated = FALSE
	var/speed_bonus_active = FALSE

/datum/action/ability/xeno_action/toggle_speed/remove_action()
	resinwalk_off(TRUE) // Ensure we remove the movespeed
	return ..()

/datum/action/ability/xeno_action/toggle_speed/can_use_action(silent = FALSE, override_flags)
	. = ..()
	if(speed_activated)
		return TRUE

/datum/action/ability/xeno_action/toggle_speed/action_activate()
	if(speed_activated)
		resinwalk_off()
		return fail_activate()
	resinwalk_on()
	succeed_activate()

/datum/action/ability/xeno_action/toggle_speed/proc/resinwalk_on(silent = FALSE)
	speed_activated = TRUE
	if(!silent)
		owner.balloon_alert(owner, "树脂行走已激活")
	if(xeno_owner.loc_weeds_type)
		speed_bonus_active = TRUE
		xeno_owner.add_movespeed_modifier(type, TRUE, 0, NONE, TRUE, -1.5)
	set_toggle(TRUE)
	RegisterSignal(owner, COMSIG_MOVABLE_MOVED, PROC_REF(resinwalk_on_moved))

/datum/action/ability/xeno_action/toggle_speed/proc/resinwalk_off(silent = FALSE)
	if(!silent)
		owner.balloon_alert(owner, "树脂行走已结束")
	if(speed_bonus_active)
		xeno_owner.remove_movespeed_modifier(type)
		speed_bonus_active = FALSE
	speed_activated = FALSE
	set_toggle(FALSE)
	UnregisterSignal(owner, COMSIG_MOVABLE_MOVED)

/datum/action/ability/xeno_action/toggle_speed/proc/resinwalk_on_moved(datum/source, atom/oldloc, direction, Forced = FALSE)
	SIGNAL_HANDLER
	if(!isturf(xeno_owner.loc) || xeno_owner.plasma_stored < 10)
		owner.balloon_alert(owner, "树脂行走已结束,没有等离子体")
		resinwalk_off(TRUE)
		return
	if(xeno_owner.loc_weeds_type)
		if(!speed_bonus_active)
			speed_bonus_active = TRUE
			xeno_owner.add_movespeed_modifier(type, TRUE, 0, NONE, TRUE, -1.5)
		xeno_owner.use_plasma(10)
		return
	if(!speed_bonus_active)
		return
	speed_bonus_active = FALSE
	xeno_owner.remove_movespeed_modifier(type)

// ***************************************
// *********** Tunnel
// ***************************************
/datum/action/ability/xeno_action/build_tunnel
	name = "Dig Tunnel"
	desc = "创建一个隧道入口. 再次使用以创建隧道出口."
	action_icon_state = "build_tunnel"
	action_icon = 'icons/Xeno/actions/hivelord.dmi'
	ability_cost = 200
	cooldown_duration = 120 SECONDS
	keybinding_signals = list(
		KEYBINDING_NORMAL = COMSIG_XENOABILITY_BUILD_TUNNEL,
	)

/datum/action/ability/xeno_action/build_tunnel/can_use_action(silent = FALSE, override_flags)
	. = ..()
	if(!.)
		return FALSE
	var/turf/T = get_turf(owner)
	if(locate(/obj/structure/xeno/tunnel) in T)
		if(!silent)
			T.balloon_alert(owner, "这里已经有隧道了")
		return
	if(!T.can_dig_xeno_tunnel())
		if(!silent)
			T.balloon_alert(owner, "无法挖掘,地形不佳")
		return FALSE
	if(owner.get_active_held_item())
		if(!silent)
			owner.balloon_alert(owner, "无法挖掘,需要空手")
		return FALSE

/datum/action/ability/xeno_action/build_tunnel/on_cooldown_finish()
	to_chat(xeno_owner, span_notice("我们准备好再次挖掘隧道了."))
	return ..()

/datum/action/ability/xeno_action/build_tunnel/action_activate()
	var/turf/T = get_turf(owner)

	xeno_owner.balloon_alert(xeno_owner, "挖掘中...")
	xeno_owner.visible_message(span_xenonotice("[xeno_owner] 开始挖出一个隧道入口."), \
	span_xenonotice("我们开始挖出一个隧道入口."), null, 5)
	if(!do_after(xeno_owner, HIVELORD_TUNNEL_DIG_TIME, NONE, T, BUSY_ICON_BUILD))
		xeno_owner.balloon_alert(xeno_owner, "挖掘已中止")
		return fail_activate()

	if(!can_use_action(TRUE))
		return fail_activate()

	T.balloon_alert(xeno_owner, "隧道已挖好")
	xeno_owner.visible_message(span_xenonotice("\The [xeno_owner] 挖出一个隧道入口."), \
	span_xenonotice("我们挖出一条隧道,并将它连接到我们的网络中."), null, 5)
	var/obj/structure/xeno/tunnel/newt = new(T, xeno_owner.get_xeno_hivenumber())

	playsound(T, 'sound/weapons/pierce.ogg', 25, 1)

	newt.creator = xeno_owner
	newt.RegisterSignal(xeno_owner, COMSIG_QDELETING, TYPE_PROC_REF(/obj/structure/xeno/tunnel, clear_creator))

	xeno_owner.tunnels.Add(newt)

	add_cooldown()

	to_chat(xeno_owner, span_xenonotice("我们现在拥有 <b>[LAZYLEN(xeno_owner.tunnels)] / [HIVELORD_TUNNEL_SET_LIMIT]</b> 条隧道."))

	newt.tunnel_desc = "[get_area(newt)] (X: [newt.x], Y: [newt.y])"

	xeno_message("[xeno_owner.name] has built a new tunnel at [newt.tunnel_desc]!", "xenoannounce", 5, xeno_owner.hivenumber)

	if(LAZYLEN(xeno_owner.tunnels) > HIVELORD_TUNNEL_SET_LIMIT) //if we exceed the limit, delete the oldest tunnel set.
		var/obj/structure/xeno/tunnel/old_tunnel = xeno_owner.tunnels[1]
		old_tunnel.deconstruct(FALSE)
		to_chat(xeno_owner, span_xenodanger("由于超出了我们的隧道上限,我们最旧的隧道已经坍塌了."))

	succeed_activate()
	playsound(T, 'sound/weapons/pierce.ogg', 25, 1)

// ***************************************
// *********** plasma transfer
// ***************************************
/datum/action/ability/activable/xeno/transfer_plasma/improved
	plasma_transfer_amount = PLASMA_TRANSFER_AMOUNT * 4
	transfer_delay = 0.5 SECONDS
	max_range = 7


/datum/action/ability/xeno_action/place_jelly_pod
	name = "Place Resin Jelly pod"
	desc = "放置一个分配器,让异形可以获取防火凝胶."
	action_icon_state = "resin_jelly_pod"
	action_icon = 'icons/Xeno/actions/hivelord.dmi'
	ability_cost = 500
	cooldown_duration = 1 MINUTES
	keybinding_signals = list(
		KEYBINDING_NORMAL = COMSIG_XENOABILITY_PLACE_JELLY_POD,
	)
	use_state_flags = ABILITY_USE_LYING

/datum/action/ability/xeno_action/place_jelly_pod/can_use_action(silent = FALSE, override_flags)
	. = ..()
	var/turf/T = get_turf(owner)
	if(!T || !T.is_weedable() || T.density)
		if(!silent)
			T.balloon_alert(owner, "无法放置舱体")
		return FALSE

	if(!xeno_owner.loc_weeds_type)
		if(!silent)
			T.balloon_alert(owner, "无法放置舱体,没有杂草")
		return FALSE

	if(!T.check_disallow_alien_fortification(owner, silent))
		return FALSE

	if(!T.check_alien_construction(owner, silent, /obj/structure/xeno/resin_jelly_pod))
		return FALSE

/datum/action/ability/xeno_action/place_jelly_pod/action_activate()
	var/turf/T = get_turf(owner)

	succeed_activate()

	playsound(owner, SFX_ALIEN_RESIN_BUILD, 25)
	var/obj/structure/xeno/resin_jelly_pod/pod = new(T, owner.get_xeno_hivenumber())
	to_chat(owner, span_xenonotice("我们将一些树脂塑造成 \a [pod]."))
	add_cooldown()

/datum/action/ability/xeno_action/create_jelly
	name = "Create Resin Jelly"
	desc = "制造一份防火凝胶."
	action_icon_state = "resin_jelly"
	action_icon = 'icons/Xeno/actions/hivelord.dmi'
	ability_cost = 100
	cooldown_duration = 20 SECONDS
	keybinding_signals = list(
		KEYBINDING_NORMAL = COMSIG_XENOABILITY_CREATE_JELLY,
	)
	use_state_flags = ABILITY_USE_LYING|ABILITY_USE_BUCKLED

/datum/action/ability/xeno_action/create_jelly/can_use_action(silent = FALSE, override_flags)
	. = ..()
	if(!.)
		return
	if(owner.l_hand || owner.r_hand)
		if(!silent)
			owner.balloon_alert(owner, "无法制作凝胶,需要空手")
		return FALSE

/datum/action/ability/xeno_action/create_jelly/action_activate()
	var/obj/item/resin_jelly/jelly = new(owner.loc)
	owner.put_in_hands(jelly)
	to_chat(owner, span_xenonotice("我们从产卵器中制造出一团树脂.")) // Ewww...
	add_cooldown()
	succeed_activate()

// ***************************************
// *********** Healing Infusion
// ***************************************
/datum/action/ability/activable/xeno/healing_infusion
	name = "Healing Infusion"
	desc = "以精神力量向一名友方异形注入再生能量,大幅提升其自然愈合能力. 如果目标无法自然愈合则无效."
	action_icon_state = "healing_infusion"
	action_icon = 'icons/Xeno/actions/hivelord.dmi'
	cooldown_duration = 12.5 SECONDS
	ability_cost = 200
	keybinding_signals = list(
		KEYBINDING_NORMAL = COMSIG_XENOABILITY_HEALING_INFUSION,
	)
	use_state_flags = ABILITY_USE_LYING
	target_flags = ABILITY_MOB_TARGET
	var/heal_range = HIVELORD_HEAL_RANGE

/datum/action/ability/activable/xeno/healing_infusion/can_use_ability(atom/target, silent = FALSE, override_flags)
	. = ..()
	if(!.)
		return

	if(!isxeno(target))
		if(!silent)
			target.balloon_alert(owner, "无法治疗,只能治疗异形")
		return FALSE
	var/mob/living/carbon/xenomorph/patient = target

	if(!CHECK_BITFIELD(use_state_flags|override_flags, ABILITY_IGNORE_DEAD_TARGET) && patient.stat == DEAD)
		if(!silent)
			target.balloon_alert(owner, "无法治疗,已死亡")
		return FALSE

	if(!check_distance(patient, silent))
		return FALSE

	if(HAS_TRAIT(patient, TRAIT_HEALING_INFUSION))
		if(!silent)
			patient.balloon_alert(owner, "无法治疗,已注入")
		return FALSE

/datum/action/ability/activable/xeno/healing_infusion/proc/check_distance(atom/target, silent)
	var/dist = get_dist(owner, target)
	if(dist > heal_range)
		if(!silent)
			target.balloon_alert(owner, "无法触及")
			to_chat(owner, span_warning("超出我们的触及范围... 我们需要再靠近 [dist - heal_range] 步!"))
		return FALSE
	else if(!line_of_sight(owner, target, heal_range))
		if(!silent)
			target.balloon_alert(owner, "无法治疗,没有视线")
		return FALSE
	return TRUE

/datum/action/ability/activable/xeno/healing_infusion/use_ability(atom/target)
	if(owner.do_actions)
		return FALSE

	owner.face_atom(target) //Face the target so we don't look stupid

	owner.visible_message(span_xenodanger("\the [owner] 向 [target] 注入了神秘能量!"), \
	span_xenodanger("我们用我们的 [src] 强化了 [target]!"))

	playsound(target, 'sound/effects/magic.ogg', 25) //Cool SFX
	playsound(owner, 'sound/effects/magic.ogg', 25) //Cool SFX
	owner.beam(target, "medbeam", time = 1 SECONDS, maxdistance = 10)
	new /obj/effect/temp_visual/telekinesis(get_turf(owner))
	new /obj/effect/temp_visual/telekinesis(get_turf(target))
	to_chat(target, span_xenodanger("随着 [owner] 的治疗能量注入我们体内,我们的伤口开始迅速愈合.")) //Let the target know.

	var/mob/living/carbon/xenomorph/patient = target

	patient.apply_status_effect(/datum/status_effect/healing_infusion, HIVELORD_HEALING_INFUSION_DURATION, HIVELORD_HEALING_INFUSION_TICKS) //per debuffs.dm

	succeed_activate()
	add_cooldown()

	if(owner.client)
		var/datum/personal_statistics/personal_statistics = GLOB.personal_statistics_list[owner.ckey]
		personal_statistics.heals++
	GLOB.round_statistics.hivelord_healing_infusions++ //Statistics
	SSblackbox.record_feedback(FEEDBACK_TALLY, "round_statistics", 1, "hivelord_healing_infusions")

// ***************************************
// *********** Sow
// ***************************************
/datum/action/ability/xeno_action/sow
	name = "Sow"
	desc = "播下一颗异形植物的种子."
	action_icon_state = HEAL_PLANT
	action_icon = 'icons/Xeno/actions/hivelord.dmi'
	ability_cost = 200
	cooldown_duration = 45 SECONDS
	use_state_flags = ABILITY_USE_LYING
	keybinding_signals = list(
		KEYBINDING_NORMAL = COMSIG_XENOABILITY_DROP_PLANT,
		KEYBINDING_ALTERNATE = COMSIG_XENOABILITY_CHOOSE_PLANT,
	)

/datum/action/ability/xeno_action/sow/can_use_action(silent = FALSE, override_flags)
	. = ..()
	if(!xeno_owner.loc_weeds_type)
		if(!silent)
			owner.balloon_alert(owner, "无法播种,没有杂草")
		return FALSE

	var/turf/T = get_turf(owner)
	if(!T.check_alien_construction(owner, silent, xeno_owner.selected_plant))
		return FALSE

/datum/action/ability/xeno_action/sow/action_activate()
	if(!xeno_owner.selected_plant)
		return FALSE

	playsound(src, SFX_ALIEN_RESIN_BUILD, 25)
	new xeno_owner.selected_plant(get_turf(owner))
	add_cooldown()
	return succeed_activate()

/datum/action/ability/xeno_action/sow/update_button_icon()
	var/plant_icon_state = GLOB.plant_choice_by_type[xeno_owner?.selected_plant]
	action_icon_state = plant_icon_state ? plant_icon_state : initial(action_icon_state)
	return ..()

///Shows a radial menu to pick the plant they wish to put down when they use the ability
/datum/action/ability/xeno_action/sow/proc/choose_plant()
	var/plant_choice = show_radial_menu(owner, owner, GLOB.plant_images_list, radius = 48)
	if(QDELETED(src) || !plant_choice)
		return
	select_plant(plant_choice)

/datum/action/ability/xeno_action/sow/proc/select_plant(plant_choice)
	if(QDELETED(xeno_owner))
		return FALSE
	for(var/obj/structure/xeno/plant/plant_type as anything in GLOB.plant_choice_by_type)
		if(GLOB.plant_choice_by_type[plant_type] != plant_choice)
			continue
		xeno_owner.selected_plant = plant_type
		xeno_owner.balloon_alert(xeno_owner, initial(plant_type.name))
		update_button_icon()
		return TRUE
	return FALSE

/datum/action/ability/xeno_action/sow/alternate_action_activate()
	INVOKE_ASYNC(src, PROC_REF(choose_plant))
	return COMSIG_KB_ACTIVATED
