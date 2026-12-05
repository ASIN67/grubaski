'use strict';

globalThis.PakerekMuscleMap = (() => {
  const neutral = '#2A303C';
  const labels = {
    chest: 'Klatka piersiowa',
    front_delts: 'Przednie aktony barków',
    side_delts: 'Boczne aktony barków',
    rear_delts: 'Tylne aktony barków',
    biceps: 'Bicepsy',
    triceps: 'Tricepsy',
    forearms: 'Przedramiona',
    abs: 'Brzuch',
    upper_back_traps: 'Górna część pleców i kaptury',
    lats: 'Najszersze grzbietu',
    lower_back: 'Dolna część pleców',
    quads: 'Czworogłowe uda',
    hamstrings: 'Tylna grupa uda',
    glutes: 'Pośladki',
    calves: 'Łydki',
  };

  const head = 'M92 11 C77 11 69 21 70 36 C65 34 64 41 68 46 L72 48 C75 56 85 61 92 61 C99 61 109 56 112 48 L116 46 C120 41 119 34 114 36 C115 21 107 11 92 11 Z';
  const outline = [
    // Neck, torso, outer leg and foot.
    'M92 49 L79 50 C80 59 77 63 68 66 C56 69 48 73 46 83 C43 97 50 108 56 118 C62 128 63 137 60 146 C54 161 53 177 55 193 C57 210 60 220 59 234 C56 244 55 254 57 267 C58 280 60 291 59 298 C58 304 49 308 49 313 C50 317 58 319 64 318 C70 316 73 312 74 308 L75 290 C77 276 82 264 82 250 C82 241 81 233 83 225 C88 208 89 190 90 177 L92 170 Z',
    // Arm and hand.
    'M57 75 C46 72 38 79 35 89 C33 97 34 106 31 116 C29 124 25 131 23 140 L19 155 C16 160 12 163 9 166 C7 168 8 172 11 171 L16 169 C15 174 14 178 15 181 C16 183 18 182 19 180 L22 174 L20 185 C20 187 23 187 24 185 L27 175 L26 184 C27 187 29 186 30 183 L32 173 L32 178 C33 181 35 179 36 176 C38 168 37 163 35 159 C39 148 45 140 47 130 C49 124 50 118 52 114 C59 104 63 94 62 85 C61 80 59 77 57 75 Z',
  ];

  const front = {
    upper_back_traps: [
      'M79 55 C77 62 71 65 66 68 Q75 69 83 73 L84 67 Z',
    ],
    side_delts: [
      'M52 76 C46 75 40 81 37 90 C35 96 36 100 37 105 Q43 100 45 92 C47 85 50 81 55 78 Z',
    ],
    front_delts: [
      'M63 73 C56 73 50 79 46 85 C43 90 42 98 44 102 C47 99 50 96 51 90 C54 82 59 79 66 75 Z',
    ],
    chest: [
      'M54 85 Q64 74 80 76 C86 77 89 80 90 85 L90 95 C89 101 85 104 79 105 C69 105 59 101 54 95 C51 92 51 89 54 85 Z',
    ],
    biceps: [
      'M46 96 C53 94 55 100 52 108 C50 115 45 123 40 125 C36 123 36 118 38 111 C40 105 42 99 46 96 Z',
    ],
    forearms: [
      'M36 122 C39 121 41 126 39 132 C37 140 31 152 27 158 L22 156 L26 141 C28 132 32 126 36 122 Z',
      'M43 126 Q46 128 44 136 C42 144 36 152 33 158 L28 159 C33 150 38 138 43 126 Z',
    ],
    abs: [
      'M72 105 Q65 104 60 100 C58 105 59 112 63 119 C68 126 69 135 69 141 L76 150 C74 142 73 133 74 126 C75 119 73 111 72 105 Z',
      'M76 107 Q83 109 90 105 L90 116 Q84 119 77 116 Z',
      'M77 119 Q84 121 90 119 L90 130 Q84 132 78 129 Z',
      'M78 132 Q84 135 90 133 L90 155 C84 151 80 144 78 132 Z',
    ],
    quads: [
      'M65 149 C58 157 56 172 57 187 C58 201 61 216 66 222 Q72 222 72 213 C69 197 65 174 70 158 Z',
      'M72 155 C76 156 82 162 84 173 C86 187 81 206 74 218 C75 207 67 186 69 173 Z',
      'M85 173 C89 184 86 205 82 215 C79 222 76 225 72 222 C77 212 83 193 85 173 Z',
    ],
    calves: [
      'M63 235 C57 240 57 251 58 263 Q60 278 63 282 C63 268 59 255 65 240 Z',
      'M77 236 C81 240 80 255 77 264 L71 282 C72 267 74 253 72 248 Z',
    ],
  };

  const back = {
    upper_back_traps: [
      'M80 55 C80 64 73 67 65 69 L54 76 C60 75 67 77 72 81 C77 85 80 92 82 98 L90 110 L90 69 C84 67 82 60 80 55 Z',
      'M68 81 C74 85 79 91 79 97 Q71 101 65 98 C60 96 58 91 58 88 Z',
    ],
    side_delts: [
      'M52 76 C46 75 40 81 37 90 C35 96 36 100 37 105 Q43 100 45 92 C47 85 50 81 55 78 Z',
    ],
    rear_delts: [
      'M55 77 C59 76 65 79 66 82 C64 89 56 95 48 98 L44 100 C45 89 48 82 55 77 Z',
    ],
    lats: [
      'M55 96 C60 100 67 105 76 103 L87 114 C83 123 76 132 68 137 C69 128 64 119 60 112 Z',
    ],
    lower_back: [
      'M87 116 Q82 128 71 138 C78 139 85 145 90 151 L90 119 Z',
    ],
    triceps: [
      'M47 98 Q53 96 53 104 C53 112 46 123 42 127 C39 129 36 126 37 121 C37 113 41 103 47 98 Z',
      'M45 106 Q42 113 41 123 C39 121 40 115 42 110 Z',
    ],
    forearms: [
      'M36 125 Q39 125 38 132 C37 142 31 152 26 157 L22 156 L26 141 C29 131 32 128 36 125 Z',
      'M42 126 C45 126 45 131 44 136 C42 144 37 150 33 158 L27 159 C34 145 38 132 42 126 Z',
    ],
    glutes: [
      'M71 141 C79 141 88 146 90 153 L90 164 C87 173 75 176 67 170 C61 166 59 158 62 152 C64 145 67 142 71 141 Z',
    ],
    hamstrings: [
      'M61 166 C63 170 67 173 71 174 C68 187 69 203 71 219 Q67 228 63 221 C58 205 56 186 58 175 Z',
      'M74 175 Q83 174 88 167 C88 183 86 202 81 218 C79 223 76 225 73 222 C71 210 71 189 74 175 Z',
    ],
    calves: [
      'M63 230 C68 229 70 236 69 246 C68 255 65 267 62 273 C59 271 57 262 57 254 C57 243 59 235 63 230 Z',
      'M73 229 C77 230 80 237 80 245 C80 257 75 267 69 274 C66 266 71 255 71 244 C70 237 70 232 73 229 Z',
    ],
  };

  const contours = {
    front: [
      'M76 56 L85 72 M77 67 Q83 75 91 76',
      'M59 85 Q68 78 81 81 M61 94 Q69 99 81 100',
      'M42 115 Q45 108 47 102 M30 146 L34 137',
      'M63 218 C66 225 68 229 72 229 Q77 228 81 220',
      'M68 235 C65 251 68 274 65 295 M60 302 Q62 307 67 307',
    ],
    back: [
      'M83 56 Q85 70 90 74 M62 75 L69 78',
      'M61 105 Q70 111 79 111 M66 111 Q74 115 77 119',
      'M40 118 Q41 111 45 104 M31 145 L34 139',
      'M63 222 Q69 229 73 230 L80 221 M68 271 Q67 284 66 295',
      'M59 302 Q62 307 67 307',
    ],
  };

  function escape(value) {
    return String(value).replace(/[&<>"']/g, (char) => ({
      '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
    })[char]);
  }

  function color(value) {
    return typeof value === 'string' && /^#[0-9a-f]{6}$/i.test(value) ? value : neutral;
  }

  function mirrored(paths) {
    const markup = paths.map((path) => `<path d="${path}"/>`).join('');
    return `${markup}<g transform="translate(184 0) scale(-1 1)">${markup}</g>`;
  }

  function region(id, paths, colors, interactive, previousColors, activeMuscle) {
    const fill = color(colors[id]);
    const previous = previousColors && color(previousColors[id]);
    const changed = Boolean(previous && fill.toLowerCase() !== previous.toLowerCase());
    const activation = interactive
      ? `role="button" tabindex="0" aria-label="${labels[id]}" aria-haspopup="dialog" data-action="rank-muscle" data-muscle="${id}"`
      : '';
    return `<g class="muscle-map-region${changed ? ' muscle-map-changed' : ''}" ${activation}
      style="--muscle-fill:${fill}${changed ? `;--muscle-previous:${previous}` : ''}"
      ${fill.toLowerCase() === '#ff3b30' ? 'data-muscle-glow=""' : ''}
      ${id === activeMuscle ? 'data-muscle-active=""' : ''}>${mirrored(paths)}</g>`;
  }

  function body(side, colors = {}, {interactive = true, label = '', activeMuscle = '', previousColors} = {}) {
    const rear = side === 'back';
    const view = rear ? 'back' : 'front';
    const fallbackLabel = rear ? 'Tył sylwetki' : 'Przód sylwetki';
    const accessibility = interactive
      ? `role="group" aria-label="${escape(label || fallbackLabel)}"`
      : label ? `role="img" aria-label="${escape(label)}"` : 'aria-hidden="true"';
    return `<svg class="muscle-map muscle-map-${view}" viewBox="0 0 184 332" ${accessibility}>
      <ellipse class="muscle-map-shadow" cx="92" cy="320" rx="49" ry="7" />
      <g class="muscle-map-base" aria-hidden="true">${mirrored(outline)}<path d="${head}"/></g>
      ${Object.entries(rear ? back : front).map(([id, paths]) =>
        region(id, paths, colors, interactive, previousColors, activeMuscle)
      ).join('')}
      <g class="muscle-map-contours" aria-hidden="true">${mirrored(contours[view])}
        <path d="${rear ? 'M92 67 V145' : 'M92 77 V130 M89 43 Q92 45 95 43'}"/>
      </g>
    </svg>`;
  }

  function mini(weights = {}) {
    const colors = Object.fromEntries(Object.entries(weights)
      .filter(([, weight]) => weight > 0)
      .map(([id, weight]) => [id, weight >= .50 ? '#B492FF' : '#6E668A']));
    const options = {interactive: false};
    return `<span class="muscle-map-mini" aria-hidden="true">${body('front', colors, options)}${body('back', colors, options)}</span>`;
  }

  return Object.freeze({body, mini});
})();
