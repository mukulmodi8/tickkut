// Policy pages. DRAFTS: have a lawyer or CA read them before launch.
import { contact } from "./contact";
import { hostTerms } from "./host-terms";
import { privacy } from "./privacy";
import { refunds } from "./refunds";
import { terms } from "./terms";

export const POLICIES = [terms, hostTerms, privacy, refunds, contact];
export const policyBySlug = (slug: string) => POLICIES.find((p) => p.slug === slug);
export type { PolicyDoc, Block } from "./types";
