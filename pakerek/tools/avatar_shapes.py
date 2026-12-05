"""Anatomical shape fields on the welded HM08 body, before UV or clothing splits."""
import numpy as np
from scipy.sparse import coo_matrix
from scipy.spatial import cKDTree


def neighbours(points, triangles):
    edges = np.unique(np.sort(triangles[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2), axis=1), axis=0)
    a, b = np.concatenate((edges[:, 0], edges[:, 1])), np.concatenate((edges[:, 1], edges[:, 0]))
    weights = 1 / np.maximum(np.linalg.norm(points[a] - points[b], axis=1), .002)
    weights /= np.bincount(a, weights, minlength=len(points))[a]
    return coo_matrix((weights, (a, b)), shape=(len(points), len(points))).tocsr()


def diffuse(field, graph, steps):
    for _ in range(steps):
        field = .52 * field + .48 * (graph @ field)
    return field


def anatomical_keys(points, triangles, weights, bones, centers, normals, load, gender):
    """Native weight, tone and regional sculpts, fitted to a fixed-length adult skeleton."""
    idx = np.unique(triangles)
    graph = neighbours(points, triangles)
    x, y, z = points.T
    mid = lambda bone: centers[bones.index(bone)]
    shoulder, elbow, wrist = [mid(bone + '_l') for bone in ('upperarm', 'lowerarm', 'hand')]
    hip, knee, ankle = [mid(bone + '_l') for bone in ('thigh', 'calf', 'foot')]
    chest, pelvis = shoulder[1] - .095, hip[1]
    waist = .61 * pelvis + .39 * chest

    def bell(value, center, width):
        return np.exp(-.5 * ((value - center) / width) ** 2)

    def sigmoid(value):
        return .5 + .5 * np.tanh(value)

    def share(prefixes):
        cols = [i for i, name in enumerate(bones) if name.startswith(prefixes)]
        return diffuse(weights[:, cols].sum(axis=1), graph, 7)

    hand = share(('hand_', 'index_', 'middle_', 'ring_', 'pinky_', 'thumb_'))
    arm = share(('upperarm_', 'lowerarm_', 'hand_', 'index_', 'middle_', 'ring_', 'pinky_', 'thumb_'))
    leg = share(('thigh_', 'calf_', 'foot_', 'toe'))
    trunk = np.clip(1 - arm - leg, 0, 1)
    mirrored = points.copy()
    mirrored[:, 0] = abs(x)
    axis = elbow - shoulder
    along = ((mirrored - shoulder) @ axis) / (axis @ axis)
    arm_center = shoulder + along[:, None] * axis
    arm_radial = mirrored - arm_center
    arm_radial[:, 0] *= np.tanh(x / .055)
    front = sigmoid(arm_radial[:, 2] / .016)
    torso_radial = np.column_stack((x, np.zeros(len(x)), z - mid('spine_02')[2]))
    leg_x = np.interp(y, [ankle[1], knee[1], hip[1]], [ankle[0], knee[0], hip[0]])
    leg_z = np.interp(y, [ankle[1], knee[1], hip[1]], [ankle[2], knee[2], hip[2]])
    leg_radial = np.column_stack((x - leg_x * np.tanh(x / .065), np.zeros(len(x)), z - leg_z))

    # Interpolate low-frequency native displacements in 3D before mesh diffusion.
    # Nearby surfaces such as the inner thighs and closed lips receive compatible fields.
    voxels, inverse = np.unique(np.floor(points[idx] / .012).astype(int), axis=0, return_inverse=True)
    count = np.bincount(inverse)
    average = coo_matrix((1 / count[inverse], (inverse, idx)), shape=(len(voxels), len(points))).tocsr()
    samples = average @ points
    d, near = cKDTree(samples).query(points, k=48)
    width = np.clip(d[:, -1:] / 2.2, .016, .048)
    kernel = np.exp(-.5 * (d / width) ** 2)
    kernel /= kernel.sum(axis=1, keepdims=True)
    spread = coo_matrix((kernel.ravel(), (np.repeat(np.arange(len(points)), near.shape[1]), near.ravel())),
                        shape=(len(points), len(voxels))).tocsr() @ average

    def organic(delta, steps=3):
        return diffuse(spread @ delta, graph, steps)

    def pair(name):
        return load('l-' + name + '-incr') + load('r-' + name + '-incr')

    def group(delta, mask):
        return delta * mask[:, None]

    # Fixed endpoints at the shoe collar, eyes, brows, scalp and fingertips. Cheeks, jaw and neck can grow.
    mouth_y = points[513, 1]
    head = share(('head',))
    lower_face = sigmoid((mouth_y + .023 - y) / .012)
    face_zone = sigmoid((y - mid('neck_01')[1] + .030) / .035)
    fixed = np.clip((1 - hand) * sigmoid((y - ankle[1] - .045) / .022) *
                    (1 - head * (1 - lower_face)), 0, 1)
    fixed[(y < ankle[1] + .018) | (y > mouth_y + .061)] = 0

    def macro(name):
        return load(f'universal-{gender}-young-' + name)

    native_high = macro('averagemuscle-maxweight')
    native_low = macro('averagemuscle-minweight')
    central = bell(y, waist, .235) * trunk
    back = sigmoid(-(z - mid('spine_02')[2]) / .05)
    abdomen = bell(y, waist, .126) * trunk
    chest_zone = bell(y, chest, .102) * trunk
    hip_zone = bell(y, pelvis - .035, .123) * (1 - arm)
    thigh_zone = bell(y, (pelvis + knee[1]) / 2, .17) * leg
    calf_zone = bell(y, knee[1] * .53 + ankle[1] * .47, .102) * leg
    face = .38 * load('head-fat-incr') + .35 * load('neck-double-incr')
    limbs = pair('upperarm-fat') + .58 * pair('lowerarm-fat')
    legs = pair('upperleg-fat') + .55 * pair('lowerleg-fat')
    buttocks = load('buttocks-volume-incr')
    circum = load('measure-waist-circ-incr')
    # The native maximum alone adds only a few cm. Add broad circumferential expansion
    # around the anatomical trunk/limb axes, retaining the native anterior/posterior distribution.
    volume = group(torso_radial, .48 * central + .10 * chest_zone)
    volume += group(leg_radial, .34 * thigh_zone + .20 * calf_zone)
    volume += group(arm_radial, .26 * arm * bell(along, .65, .63))
    fullness = organic(native_high * 1.15 + volume + .27 * circum + .30 * legs + .32 * limbs +
                       .30 * buttocks + face + .18 * load('stomach-tone-decr'))
    # A gentle anterior projection continues around the flanks, with no sagittal seam.
    fullness[:, 2] += .046 * abdomen * sigmoid((z + .005) / .049)
    thin = organic(native_low - .32 * volume - .09 * circum)
    strength = organic(macro('maxmuscle-averageweight'))
    light = organic(macro('minmuscle-averageweight'))
    arm_muscle = organic(pair('upperarm-muscle')) + .20 * arm_radial
    mid_arm = arm * bell(along, .52, .26)
    local_muscle = {
        'Muscle_Deltoids': organic(pair('upperarm-shoulder-muscle')),
        'Muscle_Pectorals': organic(load('torso-muscle-pectoral-incr')),
        'Muscle_Lats': organic(load('torso-muscle-dorsi-incr')),
        'Muscle_Biceps': group(arm_muscle, mid_arm * front),
        'Muscle_Triceps': group(arm_muscle, mid_arm * (1 - front)),
        'Muscle_Quadriceps': group(organic(pair('upperleg-muscle')), thigh_zone * (.28 + .72 * sigmoid(normals[:, 2] / .55))),
        'Muscle_Calves': group(organic(pair('lowerleg-muscle')), calf_zone),
    }
    delta_belly = group(fullness, abdomen)
    visceral = np.zeros_like(fullness)
    visceral[:, 2] = .031 * abdomen * sigmoid((z + .004) / .047)
    keys = {'Weight_Thin': thin, 'Fat_Overall': fullness, 'Build_Light': light,
            'Build_Athletic': strength + .47 * sum(local_muscle.values()), **local_muscle,
            'Fat_Abdomen_Visceral': visceral,
            'Fat_Abdomen_Subcutaneous': .24 * delta_belly + .16 * organic(circum),
            'Fat_Chest': group(.32 * fullness + .19 * organic(load('measure-bust-circ-incr')), chest_zone),
            'Fat_Thighs': group(.29 * fullness + .25 * organic(pair('upperleg-fat')), thigh_zone),
            'Fat_Hips': group(.27 * fullness + .14 * organic(load('measure-hips-circ-incr')), hip_zone),
            'Fat_BackFlanks': group(fullness, .38 * central * (.32 + .68 * back)),
            'Fat_Glutes': group(.25 * fullness + .28 * organic(buttocks), hip_zone * back),
            'Fat_Arms': group(.37 * fullness + .25 * organic(limbs), arm),
            'Fat_Calves': group(.34 * fullness + .27 * organic(pair('lowerleg-fat')), calf_zone),
            'Fat_NeckFace': group(.45 * fullness + .62 * organic(face), face_zone),
            }
    # In the axilla the arm and chest approach each other. Transport both walls with
    # the same broad displacement instead of extruding their facing normals into each other.
    axilla = (sigmoid((abs(x) - .095) / .037) * sigmoid((y - shoulder[1] + .24) / .040)
              * sigmoid((shoulder[1] + .075 - y) / .045))
    carry = np.column_stack((.035 * np.tanh(x / .14), np.zeros(len(x)), .10 * (z - shoulder[2])))
    for name in keys:
        if name.startswith('Fat_'):
            shared = carry if name == 'Fat_Overall' else np.zeros_like(carry)
            keys[name] += group(shared - keys[name], axilla)
        keys[name] = group(diffuse(keys[name], graph, 2), fixed)
    return keys, arm, along


def refine_surface(points, faces, morphs):
    """Filter exported displacements in metric space, including both sides of UV seams."""
    p, first, remap = np.unique(points.astype('f4').astype(float).round(7), axis=0,
                                return_index=True, return_inverse=True)
    tri = remap[np.asarray(faces).reshape(-1, 3)]
    def normals(vertices):
        a, b, c = vertices[tri].transpose(1, 0, 2)
        cross = np.cross(b - a, c - a)
        sums = np.zeros_like(vertices)
        for corner in tri.T:
            np.add.at(sums, corner, cross)
        return sums / np.maximum(np.linalg.norm(sums, axis=1, keepdims=True), 1e-15)

    # Average within small voxels first so dense clothing borders do not pull
    # the field toward the seam. Compact C2 kernel has zero slope at its edge.
    cells, cell = np.unique(np.floor(p / .009), axis=0, return_inverse=True)
    pool = coo_matrix((1 / np.bincount(cell)[cell], (cell, np.arange(len(p)))),
                      shape=(len(cells), len(p))).tocsr()
    radius = .094
    kernel = cKDTree(p).sparse_distance_matrix(cKDTree(pool @ p), radius, output_type='coo_matrix')
    r = kernel.data / radius
    kernel.data = (1 - r)**4 * (1 + 4*r)
    kernel = kernel.tocsr()
    total = np.asarray(kernel.sum(axis=1))
    x, y, z = p.T
    waist = np.exp(-.5 * ((y - 1.04) / .16)**2)
    ribcage = np.exp(-.5 * ((y - 1.24) / .15)**2 - .5 * (x / .32)**4)
    blend = (.5 - .5 * np.tanh((y - 1.46) / .042))[:, None]
    result = {}
    for name, (delta, original_normal) in morphs.items():
        d = delta[first].astype(float)
        filtered = (kernel @ (pool @ d)) / total
        # Preserve the fine facial field and attachment points.
        before = normals(p + d)
        d += .24 * blend * (filtered - d)
        if name.startswith('Fat_'):
            # Balance the waist against the ribs. Move both walls of the
            # axilla together, avoiding a ridge below the pectorals.
            d[:, 0] *= 1 - .24 * waist
            d[:, 2] *= 1 - .13 * waist
            if name == 'Fat_Overall':
                d[:, 0] += .021 * ribcage * np.tanh(x / .13)
                d[:, 2] += .11 * ribcage * z
        if name == "Muscle_Lats":
            # Keep the anterior axillary fold mobile as the arms lift.
            fold = np.exp(-.5 * (((abs(x) - .16) / .065)**2 +
                                 ((y - 1.30) / .085)**2 + ((z - .05) / .062)**2))
            d *= (1 - .65 * fold[:, None])
        peak = np.linalg.norm(d, axis=1).max()
        if peak < .006:
            d *= .006 / peak
        d[abs(d) < 1e-7] = 0
        dn = original_normal[first] + normals(p + d) - before
        dn[abs(dn) < 1e-6] = 0
        result[name] = d[remap], dn[remap]
    return result
