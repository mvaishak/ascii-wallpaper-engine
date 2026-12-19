import { writeFile } from 'node:fs/promises';
import { BACKGROUND_GROUPS } from 'asciify-engine/backgrounds';
import {
  BACKGROUND_IDS, CHARACTER_SETS, KIT_STYLES, SHADER_PALETTES, WRAPPED_FINISHES, loadBackground,
} from 'asciify-engine/kit';

const presets = await Promise.all(
  BACKGROUND_IDS.map(async (id) => {
    const { name, description } = await loadBackground(id);
    const group = Object.keys(BACKGROUND_GROUPS).find((key) => BACKGROUND_GROUPS[key].includes(id));
    return { id, name: id === 'wordField' ? 'Word Field' : name, description, group };
  }),
);
const title = (value) => value.split('-').map((word) => word[0].toUpperCase() + word.slice(1)).join(' ');
const finishNames = {
  ascii: 'Chars', bayer: 'Bayer', halftone: 'Dots', gradient: 'Gradient', foil: 'Gold Foil',
};
const catalog = {
  presets,
  finishes: WRAPPED_FINISHES.map((id) => ({ id, name: finishNames[id] ?? title(id) })),
  palettes: Object.keys(SHADER_PALETTES).map((id) => ({ id, name: title(id) })),
  charsets: Object.entries(CHARACTER_SETS).map(([id, { label }]) => ({ id, name: label })),
  renderStyles: Object.keys(KIT_STYLES).map((id) => ({
    id, name: id === 'ascii' || id === 'led' || id === 'cmyk' ? id.toUpperCase() : title(id),
  })),
};
await writeFile(process.argv[2], JSON.stringify(catalog));
