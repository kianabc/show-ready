import Foundation

/// Turns EditOptions into one clear instruction for the image model.
/// The guardrails section is always included: it is what keeps the edit
/// honest for a real estate listing.
public enum PromptBuilder {
    public static let guardrails = """
    STRICT RULES (this is a real estate listing photo and must stay truthful):
    - This is a retouch of the photograph provided, NOT a new picture. The result must be the same photo of the same property: flipping between the original and the edit, every edge of the building and landscaping must line up exactly.
    - Keep the exact same camera position, framing, field of view, crop and aspect ratio.
    - Do not change the architecture or anything permanent: walls, ceilings, floors, windows, doors, trim, cabinets, countertops, built-ins, fixtures, appliances, stairs, fireplaces, roof, siding, landscaping layout, fences, driveways, utility lines and the view.
    - The building must match the original exactly: the same number of doors, windows, steps, porch posts and railings, in the same positions, sizes and shapes. Do not move or redesign stairs, walkways, porches or planting beds. House and unit numbers stay exactly as photographed.
    - Do not make rooms or the lot look larger or smaller. Do not move, resize, add or remove walls, windows or doors. Under no circumstances redraw, remodel, simplify or "improve" any part of the building, whatever else this request says.
    - If a requested edit cannot be done without breaking these rules, skip that edit and leave that part of the photo unchanged.
    - Each edit applies only to things that already exist in this photo. If an edit names something that is not there (a fireplace, a TV, a lawn, light fixtures), skip it. Never create the missing thing, and never apply the edit to a different object instead.
    - Do not add furniture, decor or objects unless explicitly asked below.
    - Keep materials, colors and finishes of permanent surfaces true to life. COLOR FIDELITY: apart from any sky or time-of-day relighting asked for above (golden hour, sunset, twilight), do not warm up or cool down the photo as a whole; gray stays gray, white stays white, and every floor, wall, cabinet and countertop keeps the hue it has in the original (a cool gray vinyl plank floor must not turn into warm brown wood). Do not hide damage or defects.
    - The result must look like a real, natural photograph taken by a professional real estate photographer. No illustration, no HDR halos, no oversaturation, no visible artifacts.
    - Keep fine detail sharp. Text on real objects in the scene that remain should stay legible and unchanged. (Overlays printed on the photo itself are not scene objects.)
    """

    /// Stated before the edits as well as in the guardrails: the models weigh
    /// the opening of a prompt most, and a redrawn house is the one failure
    /// that makes a listing photo unusable.
    /// `agentToneRequests` loosens one thing only: the agent's own written
    /// requests may change the color, brightness or tone of surfaces that are
    /// already there ("make the carpet lighter"). Nothing about the building's
    /// shape, position or materials loosens.
    public static func structureLock(_ kind: PhotoKind, agentToneRequests: Bool = false) -> String {
        let specifics = kind == .interior
            ? "every wall and where it stands, the room's shape and size, ceiling height and shape, beams and soffits, every window, door, doorway and opening, closets, stairs and railings, flooring, cabinets, countertops, built-ins, light fixtures, outlets, switches and vents"
            : "the roofline, every wall, window, door, garage door, step, porch, post, railing, gutter and downspout, the siding and trim, the driveway, walkways, fences, retaining walls, planting beds, trees, the lot's shape and size, utility lines and poles, and neighboring houses"
        return """
        STRUCTURE LOCK (overrides everything else in this request): under no circumstances change the structure of the \(kind == .interior ? "home" : "house or property"). That means \(specifics) all stay exactly as photographed: same position, size, shape, count, material and color\(agentToneRequests ? " (the one exception: a surface that the agent's own requests below name explicitly may change in color, brightness or tone. Only that named surface; it stays the same surface, material, texture, shape and position. Every surface not named keeps its exact color, including other flooring in the same photo: where carpet meets wood, vinyl plank (LVP) or tile, each is a separate surface)" : ""). Nothing may be added to, moved on, removed from or redesigned in the building itself. Only loose, movable items that are not attached to the building may be removed, and only when an edit below asks for it.
        """
    }

    /// Staged results tended to look too perfect: magazine-clean, CGI-sheen,
    /// too much decor. This asks for what a real stager does in a real photo.
    static let stagingRealism = "furnish with restraint, fewer pieces than you think, the way a real stager does on a budget, not a magazine shoot. Ordinary, believable store-bought furniture in realistic materials with visible texture (fabric weave, wood grain), not glossy or plastic-smooth. Small natural imperfections: cushions and throws slightly casual, bedding with soft creases, items not perfectly symmetrical or lined up. Match the photograph exactly: the same light direction, color temperature, exposure, softness, sharpness and grain as the rest of the photo, so nothing looks pasted in or brighter than the room. Few accessories; no signs, word art or text on anything; no saturated accent colors."

    /// Staging is strictly additive in both rooms and yards: furnishings go
    /// into the photo and the building is untouchable. The agent's own words
    /// pick what to add; the style only sets the look.
    static func stagingInstructions(_ o: EditOptions, plan: String? = nil) -> String {
        let realism = stagingRealism
        let request = o.stagingRequest.trimmingCharacters(in: .whitespacesAndNewlines)
        if let plan = plan?.trimmingCharacters(in: .whitespacesAndNewlines), !plan.isEmpty {
            return matchedStaging(o, plan: plan)
        }
        if o.kind == .interior {
            let what = request.isEmpty
                ? "furniture and decor appropriate to the room's function (a bedroom gets a bed, a living room a sofa, and so on)"
                : "what the agent asked for, in this style. The agent's request: \"\(request)\". It may give the room a new use (for example a workout room or an office); stage it for that use, but the room itself does not change"
            return """
            - Virtually stage this room by ADDING furniture and decor into this exact photograph: tasteful, realistic \(o.stagingStyle.promptDescription). Add \(what). Staging is strictly additive — place furnishings into the photo and change NOTHING else:
              - The room itself is untouchable. Every wall, window, door, doorway, opening, closet, stair, floor, ceiling, light fixture, outlet, vent and piece of trim stays exactly where it is in the original, at the same size and shape. The flooring, paint colors and finishes stay exactly as photographed. Do not redraw, reshape, enlarge, remodel or "improve" the room in any way.
              - Never block a door, doorway, entrance, hallway or walkway. Every door and opening visible in the original must remain fully visible and usable, with clear space in front of it. Do not place any furniture in front of or against a door or opening, and leave realistic walking paths through the room.
              - Keep windows, fireplaces, built-ins, radiators, vents and outlets visible; do not cover or hide them.
              - Do not move, remove or replace anything already in the room. Only add.
              - Added furniture must be correctly scaled for the room and grounded with natural shadows and reflections.
              - Make it look like a real photo of a professionally staged home, not a render or a catalog: \(realism)
            """
        }
        let what = request.isEmpty
            ? "a few pieces suited to the space, such as a table and chairs or lounge seating on an existing patio or deck, and a couple of potted plants"
            : "what the agent asked for, in this style. The agent's request: \"\(request)\""
        return """
        - Virtually stage the outdoor space by ADDING outdoor furniture and accessories into this exact photograph: tasteful, realistic \(o.stagingStyle.outdoorPromptDescription). Add \(what). Staging is strictly additive — place movable items into the photo and change NOTHING else:
          - Place items only on existing flat ground: an existing patio, deck, porch, lawn or yard area. Do not build anything: no new decks, patios, pergolas, fences, walls, paths, steps, outdoor kitchens, fire pits set into the ground, or planting beds.
          - The house and lot are untouchable: every wall, window, door, step, railing, roofline, fence, driveway, walkway, tree and planting bed stays exactly as photographed, at the same size and shape.
          - Never block a door, gate, step, walkway or driveway; leave clear paths.
          - Do not move, remove or replace anything already there. Only add.
          - Added items must be correctly scaled and grounded with natural shadows that match the sunlight in the photo.
          - Make it look like a real photo of a staged yard, not a render or a catalog: \(realism)
        """
    }

    /// Staging for another angle of a room that was already staged: the same
    /// pieces in the same places, worked out from the room's fixed features.
    static func matchedStaging(_ o: EditOptions, plan: String) -> String {
        let space = o.kind == .interior ? "room" : "outdoor space"
        return """
        - Virtually stage this \(space) by ADDING furniture into this exact photograph. It is the SAME \(space.uppercased()) as another photo that was already staged, seen from a different viewpoint. Stage it with exactly the same pieces in the same places, so the two photos clearly show one \(space).
          STAGING PLAN (written from the other photo):
          \(plan)
          - First find the permanent features the plan names (walls, windows, doors, closet, fireplace and so on) in this photo. The camera is somewhere else, so left and right may be swapped and the view turned.
          - Put each piece against the same wall, window, door or feature as in the plan, at the same distance from corners and openings, facing the same way.
          - Use exactly these pieces, with the same size, shape, color, material and details. Add nothing that is not in the plan.
          - Show only pieces whose spot is inside this view. A piece whose wall or spot is outside this photo, or behind the camera, must not appear; a piece partly in view is cut off by the edge of the frame. If you cannot find the feature a piece belongs against, leave that piece out rather than guess.
          - The \(space) itself is untouchable: every wall, window, door, opening, floor, ceiling, fixture and piece of trim stays exactly as photographed, at the same size and shape. Never block a door, doorway or walkway. Do not move, remove or replace anything already there. Only add.
          - Added pieces are correctly scaled and grounded with natural shadows, and match the light, color temperature, sharpness and grain of this photo.
        """
    }

    /// Prompt for changing a version that is already edited: only what the
    /// agent asks, everything else stays as it is in that version.
    public static func revisionPrompt(_ request: String, kind: PhotoKind) -> String {
        let r = request.trimmingCharacters(in: .whitespacesAndNewlines)
        return """
        This \(kind == .interior ? "interior" : "exterior") real estate photo has already been edited and approved. Make ONLY the change requested below. Everything else stays exactly as it is in this image: every wall, window, door, floor, ceiling and fixture, every piece of furniture and decor already in it, the light, colors, white balance, framing and perspective.

        CHANGE TO MAKE:
        \(r)

        If the change is about furniture or decor already in the photo (move it, turn it, swap it, remove it), do it fully, not as a small nudge: turning a sofa to face something means redrawing that sofa from the new angle, so the camera may now see its side or its front instead of its back. "Facing" something means the seat cushions point toward it and someone sitting there would look straight at it.
        If the change adds furniture or decor, make it a realistic, ordinary piece in the same style as what is already in the photo, correctly scaled, standing on the floor with natural contact shadows, lit like the rest of the photo with the same color temperature, sharpness and grain. Leave walking paths clear and never block a door, doorway or window. Apart from what the change names, do not move, restyle or remove anything.

        \(structureLock(kind, agentToneRequests: true))

        \(guardrails)
        - The CHANGE TO MAKE above is explicitly asked for. If it adds furniture, decor or another movable object, add it: that is the one exception to the rules about adding objects. It never allows changing the building.
        """
    }

    /// Prompt for "change only the marked area": the agent's own request (and
    /// staging, if on) applied inside the mask, nothing else. The app pastes
    /// the result back over the original outside the mask, so the rest of the
    /// photo cannot change; this prompt only has to get the inside right.
    public static func markedAreaPrompt(for o: EditOptions, stagingPlan: String? = nil) -> String {
        let custom = o.customInstructions.trimmingCharacters(in: .whitespacesAndNewlines)
        var lines: [String] = []
        lines.append("Edit only the area of this \(o.kind == .interior ? "interior" : "exterior") real estate photo that is marked by the transparent part of the mask. Leave every pixel outside the marked area exactly as it is.")
        lines.append("")
        lines.append(structureLock(o.kind, agentToneRequests: true))
        lines.append("")
        lines.append("WHAT TO DO INSIDE THE MARKED AREA:")
        if !custom.isEmpty {
            lines.append(custom)
        } else if o.stagingStyle == .none {
            lines.append("Clean it up so it looks fresh and well kept, without changing what it is, its color or its material.")
        }
        if o.stagingStyle != .none {
            lines.append(stagingInstructions(o, plan: stagingPlan))
        }
        lines.append("")
        lines.append("Keep the same surface, texture, pattern, shape and position inside the marked area unless the request above changes them. Match the lighting, shadows, perspective and grain of the rest of the photo so the edit blends in invisibly at the edges.")
        lines.append("")
        lines.append(guardrails)
        return lines.joined(separator: "\n")
    }

    public static func prompt(for o: EditOptions, hasMask: Bool = false, stagingPlan: String? = nil) -> String {
        var lines: [String] = []
        lines.append("Edit this \(o.kind == .interior ? "interior" : "exterior") real estate photo so it looks professionally photographed and edited for an MLS listing.")
        lines.append("This is a retouching job on the exact photograph provided, never a redesign: the same property, from the same angle, with every permanent feature in the same place. Change only what the edits below ask for.")
        lines.append("")
        let custom = o.customInstructions.trimmingCharacters(in: .whitespacesAndNewlines)
        lines.append(structureLock(o.kind, agentToneRequests: !custom.isEmpty))
        lines.append("")
        lines.append("EDITS TO MAKE:")

        if o.colorAndExposure {
            let whites = o.kind == .interior ? "white walls and ceilings should be clean neutral white" : "white trim and siding should be clean neutral white"
            lines.append("- Professional color and exposure: balanced bright exposure, recover blown highlights and dark shadows, neutral white balance (\(whites), no yellow or blue cast), natural contrast, light noise reduction and gentle sharpening. Correct the light, not the materials: floors, cabinets, countertops, walls and other finishes keep their real colors.")
        }
        if o.lensCorrection {
            lines.append("- Correct lens problems only: remove fisheye and barrel or pincushion distortion so straight lines are straight, remove vignetting and chromatic aberration. Do not widen or narrow the view.")
        }
        if o.straightenVerticals {
            lines.append("- Make vertical lines (wall corners, door frames, window edges) perfectly vertical and level the horizon, the way a professional uses a tilt-shift or vertical correction. Do not otherwise change the perspective.")
        } else {
            lines.append("- Keep the original perspective. Only level a slightly tilted horizon if needed.")
        }
        if o.removeHarshShadows {
            lines.append("- Soften harsh, distracting shadows such as camera flash shadows and the photographer's shadow. Keep the natural shading that shows the shape of the \(o.kind == .interior ? "room" : "house and landscaping").")
        }
        if o.removeOverlays {
            lines.append("- Remove ALL graphics overlaid on the photo itself, wherever they are in the frame: watermarks, website and brokerage logos, address or caption text in the corners, MLS stamps, date stamps and banners, including partly transparent ones. These overlays are not part of the scene; rebuild the image behind them. Do not remove physical signs, house numbers or text on real objects in the scene.")
        }

        if o.removeStrayObjects {
            let examples = o.kind == .interior
                ? "a loose cable or extension cord on the floor or wall, a lone small side table, stool, box or basket sitting off in a corner"
                : "a loose cable or extension cord lying on the ground, a stray bucket, chair, box or tarp"
            lines.append("- Remove a few stray small objects that distract from the \(o.kind == .interior ? "room" : "house"): \(examples). Only freestanding items, smaller than an armchair, that are clearly not part of the building. Never remove anything attached to or built into the building (outlets, switches, vents, fixtures, railings, meters, utility and power lines), and keep the main furniture. Fill the spot with the matching floor, wall or ground behind it.")
        }

        switch o.kind {
        case .interior:
            switch o.declutter {
            case .none: break
            case .light:
                lines.append("- Light declutter: remove small loose items that make the space look messy, such as cords and cables, papers, mail, toiletries, dish racks, sponges, small countertop clutter, fridge magnets and papers, shoes, laundry, toys, pet bowls and beds, trash bins and bags. Keep all furniture, rugs, lamps, artwork and decor. Only remove loose items; nothing attached to a wall, floor or ceiling.")
            case .thorough:
                lines.append("- Thorough declutter: remove all personal and loose items (everything listed for a light declutter plus countertop appliances, bottles, clothing, bedding piles, bathroom products, and items on shelves and tables). Keep furniture, rugs, lamps and simple decor. Fill revealed areas with the matching surface behind them.")
            }
            if o.removePersonalPhotos {
                lines.append("- Remove or replace personal and identifying items: family photos become neutral artwork, and remove names, documents, calendars, diplomas, and religious or political items.")
            }
            if o.removeWindowGlare {
                lines.append("- Remove glare and hot spots on windows, glass, mirrors and glossy surfaces.")
            }
            if o.windowPull {
                lines.append("- Window pull: balance the exposure so the real outdoor view through the windows is visible and natural, not blown out white. Do not invent a different view.")
            }
            if o.removeReflections {
                lines.append("- Remove the photographer, camera, tripod and flash from mirrors and reflective surfaces.")
            }
            if o.lightsOn {
                lines.append("- Turn on the existing light fixtures (ceiling lights, pendants, lamps, under-cabinet lights) so the bulbs and shades glow softly. Keep the glow on and just around the fixtures; it must not tint the room. Do not add new fixtures.")
            }
            if o.fireInFireplace {
                lines.append("- Fireplace fire, ONLY if this photo shows a real fireplace (a masonry or gas fireplace with an open firebox, set into a wall or chimney): add a realistic, modest, warm fire inside that firebox. An oven, range, stove, cooktop, microwave, grill, heater, TV or any other appliance is NOT a fireplace: never put flames, fire or glow in or on any of them. If there is no fireplace in this photo, skip this edit entirely and add no fire anywhere.")
            }
            switch o.tvScreen {
            case .leave: break
            case .black: lines.append("- If a TV or monitor is visible, make its screen a clean, glare-free black. If there is none, skip this; never add a TV.")
            case .scenic: lines.append("- If a TV is visible, put a calm, neutral landscape image on its screen, with no text or logos. If there is none, skip this; never add a TV or put an image on anything else (windows, oven doors, mirrors, cabinets).")
            }
        case .exterior:
            switch o.sky {
            case .keep:
                lines.append("- Clean up the existing sky: remove haze, dust and color casts. Keep its general look.")
            case .cleanBlue:
                lines.append("- Replace a dull, white or gray sky with a clear, natural blue sky. Blend cleanly around the roofline, trees and wires with no halos.")
            case .blueWithClouds:
                lines.append("- Replace a dull, white or gray sky with a natural blue sky with a few soft white clouds. Blend cleanly around the roofline, trees and wires with no halos.")
            case .goldenHour:
                lines.append("- Relight the scene as late afternoon golden hour: warm, soft sunlight and a soft blue-to-warm sky. This changes light and sky only, nothing else. Keep it natural.")
            case .sunset:
                lines.append("- Replace the sky with a natural, tasteful sunset (soft orange, pink and blue tones) and match the light on the house to it. This changes light and sky only, nothing else. Do not overdo the colors.")
            }
            if o.twilight {
                lines.append("- Relight this exact photo as a professional twilight (dusk) shot: deepen the sky to early-evening blue with a soft glow at the horizon, make the existing windows glow with warm interior light, turn on existing exterior and landscape fixtures, and dim the overall exposure naturally. This is a lighting change ONLY: every brick, window, door, stair, railing, path, plant and house number stays exactly where it is in the original, at the same size and shape. Do not redraw, simplify or tidy any part of the house or yard.")
            }
            if o.greenLawn {
                lines.append("- Make existing lawn areas look healthy and evenly green and fill small bare patches. Do not add lawn where there is none, and do not change planting beds, trees or hardscape.")
            }
            if o.removeCarsAndBins {
                lines.append("- Remove temporary items: parked cars in the driveway or street in front, trash and recycling bins, hoses, toys, tools, and yard debris. Fill with the matching driveway, lawn or surface behind them.")
            }
            if o.removeSigns {
                lines.append("- Remove temporary signs (yard signs, for-sale signs, lockbox signs). Do not remove house numbers.")
            }
            lines.append("- Keep power lines, poles, neighboring houses, and street features. They are permanent and must not be removed.")
        }

        if o.stagingStyle != .none {
            lines.append(stagingInstructions(o, plan: stagingPlan))
        }

        if hasMask {
            lines.append("- Remove the objects inside the transparent masked area and fill it with what would naturally be behind them, matching surrounding surfaces, lighting and texture exactly.")
        }

        if !custom.isEmpty {
            lines.append("")
            lines.append("THE AGENT'S OWN REQUESTS (do these, as well as the edits above. They may change the look of what is already in the photo: color, brightness, tone, cleanliness. Change only the things these requests name; everything they do not name keeps its exact color and look. Skip any part that would add, remove, move or reshape part of the building):")
            lines.append(custom)
        }

        lines.append("")
        lines.append(guardrails)
        return lines.joined(separator: "\n")
    }
}
