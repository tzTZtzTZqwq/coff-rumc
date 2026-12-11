/mob/CanAllowThrough(atom/movable/mover, turf/target)
	if(mover.pass_flags & PASS_MOB)
		return TRUE
	if(..())
		return TRUE
	if(lying_angle)
		return TRUE
	if(mover.throwing && !(allow_pass_flags & PASS_THROW))
		return FALSE
	if(!mover.density)
		return TRUE

/client/verb/swap_hand()
	set hidden = 1
	if(iscarbon(mob))
		mob:swap_hand()



/client/verb/attack_self()
	set hidden = 1
	if(mob)
		mob.mode()
	return


/client/verb/toggle_throw_mode()
	set hidden = 1
	if(!iscarbon(mob))
		return
	if (!mob.stat && isturf(mob.loc) && !mob.restrained())
		mob:toggle_throw_mode()
	else
		return


/client/verb/drop_item()
	set hidden = 1
	mob.drop_item_v()
	return


/client/Center()
	/* No 3D movement in 2D spessman game. dir 16 is Z Up
	if (isobj(mob.loc))
		var/obj/O = mob.loc
		if (mob.canmove)
			return O.relaymove(mob, 16)
	*/
	return


/client/proc/Move_object(direct)
	if(!mob?.control_object)
		return

	if(mob.control_object.density)
		step(mob.control_object, direct)
		if(!mob.control_object)
			return
		mob.control_object.setDir(direct)
	else
		mob.control_object.forceMove(get_step(mob.control_object, direct))

/client/Move(atom/newloc, direction, glide_size_override)
	if(world.time < move_delay) //do not move anything ahead of this check please
		return FALSE
	next_move_dir_add = NONE
	next_move_dir_sub = NONE
	var/old_move_delay = move_delay
	move_delay = world.time + world.tick_lag //this is here because Move() can now be called mutiple times per tick
	if(!mob?.loc)
		return FALSE
	if(!newloc || !direction)
		return FALSE
	if(mob.notransform)
		return FALSE	//This is sota the goto stop mobs from moving var
	if(mob.control_object)
		return Move_object(direction)
	if(!isliving(mob))
		return mob.Move(newloc, direction)
	if(mob.stat == DEAD && !HAS_TRAIT(mob, TRAIT_IS_RESURRECTING))
		mob.ghostize()
		return FALSE

	var/mob/living/L = mob  //Already checked for isliving earlier

	if(L.remote_control) //we're controlling something, our movement is relayed to it
		return L.remote_control.relaymove(L, direction)

	if(isAI(L))
		return AIMove(newloc, direction, L)

	//Check if you are being grabbed and if so attemps to break it
	if(SEND_SIGNAL(L, COMSIG_LIVING_DO_MOVE_RESIST) & COMSIG_LIVING_RESIST_SUCCESSFUL)
		return

	if(L.pulledby)
		if(L.incapacitated(TRUE))
			return
		else if(L.restrained(RESTRAINED_NECKGRAB))
			move_delay = world.time + 1 SECONDS //to reduce the spam
			to_chat(src, span_warning("你被束缚住了! 你无法移动!"))
			return
		else
			move_delay = world.time + 1 SECONDS
			return L.do_move_resist_grab()

	if(L.buckled)
		return L.buckled.relaymove(L, direction)

	if(!L.canmove)
		return

	if(isobj(L.loc) || ismob(L.loc))//Inside an object, tell it we moved
		var/atom/O = L.loc
		return O.relaymove(L, direction)

	var/tile_slowdown = mob.next_move_slowdown
	var/add_delay = mob.cached_multiplicative_slowdown + tile_slowdown
	mob.next_move_slowdown = 0
	var/pixel_walk = iscarbon(L) && HAS_TRAIT(L, TRAIT_PIXEL_MOVEMENT) && !L.lying_angle && !L.throwing && !L.inertia_dir && isopenturf(L.loc) && !isspaceturf(L.loc)
	if(!pixel_walk)
		mob.set_glide_size(DELAY_TO_GLIDE_SIZE(add_delay * ((NSCOMPONENT(direction) && EWCOMPONENT(direction)) ? DIAG_MOVEMENT_ADDED_DELAY_MULTIPLIER : 1))) // set it now in case of pulled objects
	//If the move was recent, count using old_move_delay
	//We want fractional behavior and all
	if(old_move_delay + world.tick_lag > world.time)
		//Yes this makes smooth movement stutter if add_delay is too fractional
		//Yes this is better then the alternative
		move_delay = old_move_delay
	else
		move_delay = world.time

	L.last_move_intent = world.time + 1 SECONDS

	if(L.lying_angle)
		if(!L.can_crawl)
			return
		if(!L.crawl_checks(newloc))
			return
		if(L.do_actions)
			return
		if(!do_after(L, add_delay * 2, NONE, L, extra_checks = CALLBACK(L, TYPE_PROC_REF(/mob/living, crawl_checks), newloc)))
			return
		L.crawling = TRUE

	if(L.has_status_effect(STATUS_EFFECT_CONFUSED))
		var/newdir = 0
		if(L.AmountConfused() > 40)
			newdir = pick(GLOB.alldirs)
		else if(prob(L.AmountConfused() * 1.5))
			newdir = angle2dir(dir2angle(direction) + pick(90, -90))
		else if(prob(L.AmountConfused() * 3))
			newdir = angle2dir(dir2angle(direction) + pick(45, -45))
		if(newdir)
			direction = newdir
			newloc = get_step(L, direction)

	if(pixel_walk)
		var/mob/living/carbon/walker = L
		var/turf/start_turf = walker.loc
		var/diagonal = ISDIAGONALDIR(direction)
		var/step_delay = add_delay * (diagonal ? DIAG_MOVEMENT_ADDED_DELAY_MULTIPLIER : 1)
		var/tile_size = world.icon_size
		var/pixels = clamp(round(tile_size * world.tick_lag / max(step_delay, world.tick_lag)), 1, tile_size / 2)
		var/step_interval = max(world.tick_lag, step_delay * pixels / tile_size)
		// Without LONG_GLIDE, BYOND measures a diagonal glide along the hypotenuse.
		var/glide_distance = diagonal && !(walker.appearance_flags & LONG_GLIDE) ? pixels * sqrt(2) : pixels
		walker.set_glide_size(glide_distance * world.tick_lag / step_interval)
		walk(walker, 0)
		var/mob/living/carbon/human/pulled_human = walker.get_pixel_pull_target()
		if(pulled_human)
			. = walker.move_with_pixel_pull(direction, pixels, pulled_human)
		else
			. = walker.move_in_pixels(direction, pixels, allow_push = TRUE)
		// Terrain slowdown applies until the next turf transition, just as it does for a full tile step.
		if(!QDELETED(walker) && walker.loc == start_turf)
			walker.next_move_slowdown += tile_slowdown
		move_delay = world.time + step_interval
		return

	. = ..()

	if((direction & (direction - 1)) && mob.loc == newloc) //moved diagonally successfully
		add_delay *= DIAG_MOVEMENT_ADDED_DELAY_MULTIPLIER
	mob.set_glide_size(DELAY_TO_GLIDE_SIZE(add_delay))
	move_delay += add_delay

/// Side length of a standing carbon's body collision box, centered on its pixel position.
#define PIXEL_WALK_BODY_SIZE 12

/// Walk as far as the body fits, then try to push one body at the point of contact.
/mob/living/carbon/proc/move_in_pixels(direction, pixels, allow_push = FALSE, mob/living/carbon/human/pulled_human, pull_distance)
	var/delta_x = (direction & EAST ? 1 : 0) - (direction & WEST ? 1 : 0)
	var/delta_y = (direction & NORTH ? 1 : 0) - (direction & SOUTH ? 1 : 0)
	if(pixels <= 0 || !HAS_TRAIT(src, TRAIT_PIXEL_MOVEMENT) || !isturf(loc) || (!delta_x && !delta_y))
		return FALSE
	var/list/checked_bodies = list()
	var/list/blocking_bodies = allow_push ? list() : null
	var/clear_pixels = clear_pixel_walk_distance(delta_x, delta_y, pixels, checked_bodies, blocking_bodies)
	var/moved = clear_pixels && apply_pixel_walk(direction, delta_x, delta_y, clear_pixels, checked_bodies, pulled_human, pull_distance)
	if(length(blocking_bodies) != 1 || (clear_pixels && !moved) || QDELETED(src) || !isturf(loc))
		return moved
	if(!clear_pixels && (SEND_SIGNAL(src, COMSIG_MOVABLE_PRE_MOVE, loc, direction) & COMPONENT_MOVABLE_BLOCK_PRE_MOVE))
		return FALSE
	if(QDELETED(src) || !isturf(loc))
		return moved
	var/remaining_pixels = pixels - clear_pixels
	var/pushed = push_pixel_contact(blocking_bodies[1], direction, remaining_pixels)
	// A diagonal walker can continue past the body once their sides no longer overlap.
	var/follow_pixels = ISDIAGONALDIR(direction) ? remaining_pixels : pushed
	return (pushed > 0 && !QDELETED(src) && move_in_pixels(direction, follow_pixels)) || moved

/// Apply a checked pixel step, using normal Move for crossing turf boundaries.
/mob/living/carbon/proc/apply_pixel_walk(direction, delta_x, delta_y, pixels, list/checked_bodies, mob/living/carbon/human/pulled_human, pull_distance)
	var/turf/start_turf = loc
	var/tile_size = world.icon_size
	var/half_tile = tile_size / 2
	var/next_x = step_x + pixels * delta_x
	var/next_y = step_y + pixels * delta_y
	var/absolute_x
	var/absolute_y
	if(pulled_human)
		absolute_x = start_turf.x * tile_size + next_x
		absolute_y = start_turf.y * tile_size + next_y
	var/crossing_dir = (next_x < -half_tile ? WEST : next_x >= half_tile ? EAST : NONE) | (next_y < -half_tile ? SOUTH : next_y >= half_tile ? NORTH : NONE)
	if(crossing_dir)
		var/turf/destination = get_step(start_turf, crossing_dir)
		var/datum/callback/follow_step
		if(pulled_human)
			follow_step = CALLBACK(src, PROC_REF(follow_pixel_pull), pulled_human, pull_distance, absolute_x, absolute_y)
		var/crossed = destination && Move(destination, crossing_dir, null, checked_bodies, follow_step)
		if(QDELETED(src))
			return FALSE
		if(loc == start_turf)
			// Retry the two axes separately so a fallback never uses an unchecked path.
			if(ISDIAGONALDIR(crossing_dir))
				return move_in_pixels(NSCOMPONENT(crossing_dir), pixels, FALSE, pulled_human, pull_distance) || move_in_pixels(EWCOMPONENT(crossing_dir), pixels, FALSE, pulled_human, pull_distance)
			return FALSE
		// A bump or turf hook can move the mob without completing the requested Move.
		if(!crossed || loc != destination)
			return TRUE
		next_x -= (destination.x - start_turf.x) * tile_size
		next_y -= (destination.y - start_turf.y) * tile_size
	else
		if(SEND_SIGNAL(src, COMSIG_MOVABLE_PRE_MOVE, start_turf, direction) & COMPONENT_MOVABLE_BLOCK_PRE_MOVE)
			return FALSE
		if(QDELETED(src) || loc != start_turf)
			return FALSE
		if(pulled_human && (!follow_pixel_pull(pulled_human, pull_distance, absolute_x, absolute_y) || QDELETED(src) || loc != start_turf))
			return FALSE
		if(!(atom_flags & DIRLOCK))
			setDir(direction)
		if(interactee)
			unset_interaction()

	// Keep BYOND's bounds in the center turf so tile-based interactions still see one location.
	if(bound_width != 1 || bound_height != 1)
		bound_width = 1
		bound_height = 1
		bound_x = half_tile
		bound_y = half_tile
	step_x = clamp(next_x, -half_tile, half_tile - 1)
	step_y = clamp(next_y, -half_tile, half_tile - 1)
	return TRUE

/// Sweep the body along the requested step, stopping just before it overlaps another body.
/mob/living/carbon/proc/clear_pixel_walk_distance(delta_x, delta_y, pixels, list/checked_bodies, list/blocking_bodies)
	var/turf/start_turf = loc
	var/tile_size = world.icon_size
	var/requested_pixels = pixels
	var/mob/living/carbon/xenomorph/xeno_walker = src
	for(var/mob/living/carbon/body in range(1, start_turf))
		if(body == src || QDELETED(body) || !isturf(body.loc) || body.status_flags & INCORPOREAL || CHECK_MULTIPLE_BITFIELDS(body.pass_flags, HOVERING))
			continue
		// Let Enter and Bump handle grid movers when the step crosses a tile boundary.
		if(!HAS_TRAIT(body, TRAIT_PIXEL_MOVEMENT))
			continue
		if(body.CanPass(src, start_turf))
			continue
		checked_bodies += body
		// A hive-mate that would let us swap at tile scale can be passed at pixel scale.
		if(istype(xeno_walker) && xeno_walker.can_pass_pixel_hivemate(body))
			continue
		var/separation_x = (start_turf.x - body.x) * tile_size + step_x - body.step_x
		var/separation_y = (start_turf.y - body.y) * tile_size + step_y - body.step_y
		var/previous_overlap = max(0, PIXEL_WALK_BODY_SIZE - abs(separation_x)) * max(0, PIXEL_WALK_BODY_SIZE - abs(separation_y))
		// Check one pixel past the shortest path to recognize bodies tied at the contact point.
		var/check_distance = blocking_bodies ? min(requested_pixels, pixels + 1) : pixels
		for(var/step_distance in 1 to check_distance)
			var/overlap_x = max(0, PIXEL_WALK_BODY_SIZE - abs(separation_x + delta_x * step_distance))
			var/overlap_y = max(0, PIXEL_WALK_BODY_SIZE - abs(separation_y + delta_y * step_distance))
			var/overlap = overlap_x * overlap_y
			// Spawns and forced moves can overlap bodies. Allow steps that separate them.
			if(overlap && overlap >= previous_overlap)
				if(blocking_bodies)
					if(step_distance <= pixels)
						blocking_bodies.Cut()
					blocking_bodies += body
				pixels = step_distance - 1
				break
			previous_overlap = overlap
		if(!pixels && !blocking_bodies)
			return 0
	return pixels

/// Absolute pixel coordinate that increases in the given cardinal direction.
/mob/living/carbon/proc/pixel_walk_coordinate(direction)
	if(NSCOMPONENT(direction))
		return (y * world.icon_size + step_y) * (direction == NORTH ? 1 : -1)
	return (x * world.icon_size + step_x) * (direction == EAST ? 1 : -1)

/// Human-to-human pulls use pixel following while both are on ordinary floors.
/mob/living/carbon/proc/get_pixel_pull_target()
	if(!ishuman(src) || !ishuman(pulling) || !HAS_TRAIT(src, TRAIT_PIXEL_MOVEMENT) || lying_angle || buckled || throwing || inertia_dir || !isopenturf(loc) || isspaceturf(loc))
		return null
	var/mob/living/carbon/human/body = pulling
	if(QDELETED(body) || !HAS_TRAIT(body, TRAIT_PIXEL_MOVEMENT) || body.pulledby != src || body.anchored || body.buckled || body.throwing || body.inertia_dir || z != body.z || !isopenturf(body.loc) || isspaceturf(body.loc))
		return null
	return body

/// Advance in pairs so an obstacle stops a taut pull at its last valid pixel.
/mob/living/carbon/proc/move_with_pixel_pull(direction, pixels, mob/living/carbon/human/body)
	var/gap_x = abs(pixel_walk_coordinate(EAST) - body.pixel_walk_coordinate(EAST))
	var/gap_y = abs(pixel_walk_coordinate(NORTH) - body.pixel_walk_coordinate(NORTH))
	// Keep a small gap so the body can step first without overlapping the puller.
	var/pull_distance = clamp(max(gap_x, gap_y), PIXEL_WALK_BODY_SIZE + 2, world.icon_size)
	var/moved = FALSE
	for(var/step_number in 1 to pixels)
		if(QDELETED(src))
			return moved
		if(get_pixel_pull_target() != body)
			return move_in_pixels(direction, pixels - step_number + 1) || moved
		if(!move_in_pixels(direction, 1, FALSE, body, pull_distance))
			break
		moved = TRUE
	return moved

/// Move a taut pull just far enough to let the puller's checked step commit.
/mob/living/carbon/proc/follow_pixel_pull(mob/living/carbon/human/body, pull_distance, next_x, next_y)
	if(get_pixel_pull_target() != body)
		return TRUE
	var/body_x = body.pixel_walk_coordinate(EAST)
	var/body_y = body.pixel_walk_coordinate(NORTH)
	// If a grab started at an extreme offset, allow steps that don't widen that gap.
	var/limit_x = max(pull_distance, abs(pixel_walk_coordinate(EAST) - body_x))
	var/limit_y = max(pull_distance, abs(pixel_walk_coordinate(NORTH) - body_y))
	var/gap_x = next_x - body_x
	var/gap_y = next_y - body_y
	var/follow_direction = (gap_x > limit_x ? EAST : gap_x < -limit_x ? WEST : NONE) | (gap_y > limit_y ? NORTH : gap_y < -limit_y ? SOUTH : NONE)
	if(!follow_direction)
		return TRUE

	var/atom/movable/previous_puller = body.moving_from_pull
	var/was_pushing = body.now_pushing
	body.moving_from_pull = src
	body.now_pushing = TRUE
	body.set_glide_size(glide_size)
	body.move_in_pixels(follow_direction, 1)
	if(!QDELETED(body))
		body.moving_from_pull = previous_puller
		body.now_pushing = was_pushing
	if(get_pixel_pull_target() != body)
		return TRUE
	return abs(next_x - body.pixel_walk_coordinate(EAST)) <= limit_x && abs(next_y - body.pixel_walk_coordinate(NORTH)) <= limit_y

/// On a diagonal, push along the contact normal and only as long as the bodies still touch.
/mob/living/carbon/proc/push_pixel_contact(mob/living/carbon/body, direction, pixels)
	if(QDELETED(body))
		return 0
	if(!ISDIAGONALDIR(direction))
		return push_pixel_body(body, direction, pixels)
	var/push_direction = EWCOMPONENT(direction)
	var/slide_direction = NSCOMPONENT(direction)
	if(body.pixel_walk_coordinate(push_direction) - pixel_walk_coordinate(push_direction) != PIXEL_WALK_BODY_SIZE)
		push_direction = NSCOMPONENT(direction)
		slide_direction = EWCOMPONENT(direction)
	var/side_gap = body.pixel_walk_coordinate(slide_direction) - pixel_walk_coordinate(slide_direction)
	var/contact_pixels = min(pixels, side_gap + PIXEL_WALK_BODY_SIZE - 1)
	return push_pixel_body(body, push_direction, contact_pixels)

/// Move a single body ahead of this walker and return the usable displacement.
/mob/living/carbon/proc/push_pixel_body(mob/living/carbon/body, direction, pixels)
	if(pixels <= 0 || QDELETED(body) || anchored || buckled || pulling || pulledby || now_pushing)
		return 0
	if(body.anchored || body.buckled || body.pulling || body.pulledby || body.now_pushing || body.lying_angle || body.throwing || body.inertia_dir)
		return 0
	if(!(body.status_flags & CANPUSH) || mob_size < body.mob_size || move_force < body.move_resist * MOVE_FORCE_PUSH_RATIO)
		return 0
	var/turf/start_turf = body.loc
	if(!isopenturf(start_turf) || isspaceturf(start_turf) || z != body.z || !Adjacent(body))
		return 0
	if(loc != start_turf && (start_turf.density || !start_turf.ClickCross(REVERSE_DIR(direction), FALSE, body, src)))
		return 0
	var/side_direction = NSCOMPONENT(direction) ? EAST : NORTH
	var/body_position = body.pixel_walk_coordinate(direction)
	var/body_side_position = body.pixel_walk_coordinate(side_direction)
	if(body_position - pixel_walk_coordinate(direction) != PIXEL_WALK_BODY_SIZE || abs(body_side_position - pixel_walk_coordinate(side_direction)) > PIXEL_WALK_BODY_SIZE)
		return 0
	var/mob/living/carbon/human/human_target
	if(isxeno(src) && ishuman(body))
		human_target = body
		if(a_intent != INTENT_DISARM || !COOLDOWN_FINISHED(human_target, xeno_push_delay))
			return 0

	// Move up to the turf edge first, so an obstacle in the next turf doesn't cancel the clear part.
	var/positive_axis = direction & (NORTH | EAST)
	var/axis_offset = NSCOMPONENT(direction) ? body.step_y : body.step_x
	var/edge_distance = world.icon_size / 2 - (positive_axis ? 1 + axis_offset : -axis_offset)
	var/in_tile = clamp(edge_distance, 0, pixels)
	body.set_glide_size(glide_size)
	body.now_pushing = TRUE
	if(in_tile)
		body.move_in_pixels(direction, in_tile)
	if(QDELETED(body))
		return 0
	if(in_tile < pixels && body.loc == start_turf && body.pixel_walk_coordinate(direction) - body_position == in_tile)
		body.move_in_pixels(direction, pixels - in_tile)
	if(QDELETED(body))
		return 0
	body.now_pushing = FALSE
	if(body.z != start_turf.z || body.pixel_walk_coordinate(side_direction) != body_side_position)
		return 0
	var/pushed = clamp(body.pixel_walk_coordinate(direction) - body_position, 0, pixels)
	if(pushed && human_target)
		COOLDOWN_START(human_target, xeno_push_delay, XENO_HUMAN_PUSHED_DELAY)
	return pushed

#undef PIXEL_WALK_BODY_SIZE

///Process_Spacemove
///Called by /client/Move()
///For moving in space
///Return 1 for movement 0 for none
/mob/proc/Process_Spacemove(check_drift = 0)

	if(!Check_Dense_Object()) //Nothing to push off of so end here
		return 0

	if(restrained()) //Check to see if we can do things
		return 0

	//Check to see if we slipped
	if(prob(Process_Spaceslipping(5)))
		to_chat(src, span_boldnotice("你滑倒了!"))
		step(src, src.inertia_dir)
		return 0
	//If not then we can reset inertia and move
	inertia_dir = 0
	return 1

/mob/proc/Check_Dense_Object() //checks for anything to push off in the vicinity. also handles magboots on gravity-less floors tiles

	var/dense_object = 0
	for(var/turf/turf in oview(1,src))
		if(istype(turf,/turf/open/space))
			continue

		if(istype(src,/mob/living/carbon/human/))  // Only humans can wear magboots, so we give them a chance to.
			var/mob/living/carbon/human/H = src
			if((istype(turf,/turf/open/floor)) && !(istype(H.shoes, /obj/item/clothing/shoes/magboots) && (H.shoes.inventory_flags & NOSLIPPING)))
				continue


		else
			if(istype(turf,/turf/open/floor)) // No one else gets a chance.
				continue



		/*
		if(istype(turf,/turf/open/floor) && (src.flags & NOGRAV))
			continue
		*/


		dense_object++
		break

	if(!dense_object && (locate(/obj/structure/lattice) in oview(1, src)))
		dense_object++

	//Lastly attempt to locate any dense objects we could push off of
	//TODO: If we implement objects drifing in space this needs to really push them
	//Due to a few issues only anchored and dense objects will now work.
	if(!dense_object)
		for(var/obj/O in oview(1, src))
			if((O) && (O.density) && (O.anchored))
				dense_object++
				break

	return dense_object


/mob/proc/Process_Spaceslipping(prob_slip = 5)
	//Setup slipage
	//If knocked out we might just hit it and stop.  This makes it possible to get dead bodies and such.
	if(stat)
		prob_slip = 0  // Changing this to zero to make it line up with the comment.

	prob_slip = round(prob_slip)
	return(prob_slip)


/client/proc/check_has_body_select()
	return mob?.hud_used?.zone_sel && istype(mob.hud_used.zone_sel, /atom/movable/screen/zone_sel)


/client/verb/body_toggle_head()
	set name = "body-toggle-head"
	set hidden = TRUE

	if(!check_has_body_select())
		return

	var/next_in_line
	switch(mob.zone_selected)
		if(BODY_ZONE_HEAD)
			next_in_line = BODY_ZONE_PRECISE_EYES
		if(BODY_ZONE_PRECISE_EYES)
			next_in_line = BODY_ZONE_PRECISE_MOUTH
		else
			next_in_line = BODY_ZONE_HEAD

	var/atom/movable/screen/zone_sel/selector = mob.hud_used.zone_sel
	selector.set_selected_zone(next_in_line, mob)


/client/verb/body_r_arm()
	set name = "body-r-arm"
	set hidden = TRUE

	if(!check_has_body_select())
		return

	var/next_in_line
	switch(mob.zone_selected)
		if(BODY_ZONE_R_ARM)
			next_in_line = BODY_ZONE_PRECISE_R_HAND
		else
			next_in_line = BODY_ZONE_R_ARM

	var/atom/movable/screen/zone_sel/selector = mob.hud_used.zone_sel
	selector.set_selected_zone(next_in_line, mob)


/client/verb/body_chest()
	set name = "body-chest"
	set hidden = TRUE

	if(!check_has_body_select())
		return

	var/atom/movable/screen/zone_sel/selector = mob.hud_used.zone_sel
	selector.set_selected_zone(BODY_ZONE_CHEST, mob)


/client/verb/body_l_arm()
	set name = "body-l-arm"
	set hidden = TRUE

	if(!check_has_body_select())
		return

	var/next_in_line
	switch(mob.zone_selected)
		if(BODY_ZONE_L_ARM)
			next_in_line = BODY_ZONE_PRECISE_L_HAND
		else
			next_in_line = BODY_ZONE_L_ARM

	var/atom/movable/screen/zone_sel/selector = mob.hud_used.zone_sel
	selector.set_selected_zone(next_in_line, mob)


/client/verb/body_r_leg()
	set name = "body-r-leg"
	set hidden = TRUE

	if(!check_has_body_select())
		return

	var/next_in_line
	switch(mob.zone_selected)
		if(BODY_ZONE_R_LEG)
			next_in_line = BODY_ZONE_PRECISE_R_FOOT
		else
			next_in_line = BODY_ZONE_R_LEG

	var/atom/movable/screen/zone_sel/selector = mob.hud_used.zone_sel
	selector.set_selected_zone(next_in_line, mob)


/client/verb/body_groin()
	set name = "body-groin"
	set hidden = TRUE

	if(!check_has_body_select())
		return

	var/atom/movable/screen/zone_sel/selector = mob.hud_used.zone_sel
	selector.set_selected_zone(BODY_ZONE_PRECISE_GROIN, mob)


/client/verb/body_l_leg()
	set name = "body-l-leg"
	set hidden = TRUE

	if(!check_has_body_select())
		return

	var/next_in_line
	switch(mob.zone_selected)
		if(BODY_ZONE_L_LEG)
			next_in_line = BODY_ZONE_PRECISE_L_FOOT
		else
			next_in_line = BODY_ZONE_L_LEG

	var/atom/movable/screen/zone_sel/selector = mob.hud_used.zone_sel
	selector.set_selected_zone(next_in_line, mob)


/mob/proc/toggle_move_intent(new_intent)
	if(!isnull(new_intent))
		if(new_intent == m_intent)
			return FALSE
		m_intent = new_intent
	else
		if(m_intent == MOVE_INTENT_RUN)
			m_intent = MOVE_INTENT_WALK
		else
			m_intent = MOVE_INTENT_RUN

	SEND_SIGNAL(src, COMSIG_MOB_TOGGLEMOVEINTENT, m_intent)

	if(hud_used?.static_inventory)
		for(var/atom/movable/screen/mov_intent/selector in hud_used.static_inventory)
			selector.update_icon()

	return TRUE


/mob/living/toggle_move_intent(new_intent)
	. = ..()
	if(!.)
		return
	update_move_intent_effects()


/mob/living/carbon/human/toggle_move_intent(new_intent)
	if((m_intent == MOVE_INTENT_WALK || new_intent == MOVE_INTENT_RUN) && (staminaloss >= 0 || (species.species_flags & NO_STAMINA)))
		return
	return ..()

/mob/living/carbon/xenomorph/hivemind/toggle_move_intent(new_intent)
	return

/mob/living/proc/update_move_intent_effects()
	if(status_flags & INCORPOREAL)
		return FALSE
	switch(m_intent)
		if(MOVE_INTENT_WALK)
			add_movespeed_modifier(MOVESPEED_ID_MOB_WALK_RUN_CONFIG_SPEED, TRUE, 100, NONE, TRUE, MOB_WALK_MOVE_MOD + CONFIG_GET(number/movedelay/walk_delay))
		if(MOVE_INTENT_RUN)
			add_movespeed_modifier(MOVESPEED_ID_MOB_WALK_RUN_CONFIG_SPEED, TRUE, 100, NONE, TRUE, MOB_RUN_MOVE_MOD + CONFIG_GET(number/movedelay/run_delay))

/mob/proc/cadecheck()
	var/list/coords = list(list(x + 1, y, z), list(x, y + 1, z), list(x - 1, y, z), list(x, y - 1, z))
	for(var/i in coords)
		var/list/L = i
		var/turf/T = locate(L[1], L[2], L[3])
		for(var/obj/structure/barricade/B in T.contents)
			return TRUE
	return FALSE
