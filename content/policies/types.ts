/** A paragraph, or a bullet list. */
export type Block = string | { list: string[] };
export interface Section { h: string; body: Block[]; /** anchor, e.g. /policies/contact#grievance */ id?: string }
export interface PolicyDoc { slug: string; title: string; short: string; sections: Section[] }
