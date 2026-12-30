export type Solution = { text: string; risk: string; consequence: string };

/** Les textes contiennent {A} et {B}, remplacés par deux joueurs tirés au sort. */
export type Scenario = {
  id: string;
  pack: string;
  title: string;
  problem: string;
  twist: string;
  /** Toujours 5 : la dernière (indice 4) est « on ne tranche pas ». */
  solutions: Solution[];
};

export const UNDECIDED = 4;

export const fill = (text: string, a: string, b: string): string =>
  text.replace(/\{([AB])\}/g, (_, k) => (k === 'A' ? a : b));
