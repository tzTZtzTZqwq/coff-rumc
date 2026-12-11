/*!
 * This element allows the mob its attached to the ability to click an adjacent mob by clicking a distant atom
 * that is in the general direction relative to the parent.
 */
/datum/element/directional_attack/Attach(datum/target)
	. = ..()
	if(!ismob(target))
		return ELEMENT_INCOMPATIBLE

	RegisterSignal(target, COMSIG_MOB_ATTACK_RANGED, PROC_REF(on_ranged_attack))

/datum/element/directional_attack/Detach(datum/source, ...)
	. = ..()
	UnregisterSignal(source, COMSIG_MOB_ATTACK_RANGED)

/**
 * This proc handles clicks on tiles that aren't adjacent to the source mob
 * In addition to clicking the distant tile, it checks the tile in the direction and clicks the mob in the tile if there is one
 * Arguments:
 * * source - The mob clicking
 * * clicked_atom - The atom being clicked (should be a distant one)
 * * click_params - Miscellaneous click parameters, passed from Click itself
 */
/datum/element/directional_attack/proc/on_ranged_attack(mob/source, atom/clicked_atom, click_params)
	SIGNAL_HANDLER

	if(!(source?.client?.prefs?.toggles_gameplay & DIRECTIONAL_ATTACKS))
		return

	if(QDELETED(clicked_atom))
		return

	if(isxeno(source) && HAS_TRAIT(source, TRAIT_PIXEL_MOVEMENT))
		var/mob/living/pixel_target = get_pixel_xeno_target(source, clicked_atom)
		if(pixel_target)
			source.next_click = world.time - 1
			INVOKE_ASYNC(source, TYPE_PROC_REF(/mob, ClickOn), pixel_target, get_turf(pixel_target), click_params)
		return

	var/turf/turf_to_check = get_step(source, angle_to_dir(Get_Angle(source, clicked_atom)))
	if(!turf_to_check || !source.Adjacent(turf_to_check))
		return

	var/mob/living/target_mob = locate() in turf_to_check
	if(!target_mob || target_mob.stat == DEAD)
		return
	if(ishuman(source))
		var/mob/living/carbon/human/source_human = source
		if(ishuman(target_mob))
			var/mob/living/carbon/human/target_human = target_mob
			if(source_human.wear_id?.iff_signal & target_human.wear_id?.iff_signal)
				return
		else if(isxeno(target_mob))
			var/mob/living/carbon/xenomorph/xeno_target = target_mob
			if(source_human.wear_id && CHECK_BITFIELD(xeno_target.xeno_iff_check(), source_human.wear_id?.iff_signal))
				return //Do not hit friend with tag!
	else if(source.faction == GLOB.faction_to_iff[target_mob.faction])
		return

	//This is here to undo the +1 the click on the distant turf adds so we can click the mob near us
	source.next_click = world.time - 1
	INVOKE_ASYNC(source, TYPE_PROC_REF(/mob, ClickOn), target_mob, turf_to_check, click_params)

/// A pixel walker can aim at a reachable enemy beside it, even on the same turf.
/datum/element/directional_attack/proc/get_pixel_xeno_target(mob/living/carbon/xenomorph/source, atom/clicked_atom)
	var/turf/origin = source.loc
	if(!istype(origin))
		return null
	var/aim_angle = Get_Angle(source, clicked_atom, use_step_offsets = TRUE)
	var/closest_distance = INFINITY
	var/mob/living/closest_target
	for(var/mob/living/target in range(1, origin))
		if(target == source || target.stat == DEAD || source.issamexenohive(target) || !isturf(target.loc))
			continue
		if(get_between_angles(aim_angle, Get_Angle(source, target, use_step_offsets = TRUE)) > 22.5)
			continue
		if(!source.CanReach(target))
			continue
		var/dx = (target.x - source.x) * world.icon_size + target.step_x - source.step_x
		var/dy = (target.y - source.y) * world.icon_size + target.step_y - source.step_y
		var/distance = dx * dx + dy * dy
		if(distance < closest_distance)
			closest_distance = distance
			closest_target = target
	return closest_target
