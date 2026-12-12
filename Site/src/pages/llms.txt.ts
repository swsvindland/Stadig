import type { APIRoute } from "astro";
import { brand, apps, premium, llmsSummary, pageCopy } from "../content/site";

export const GET: APIRoute = () => {
  const lines = [
    `# ${brand.name}`,
    ``,
    `> ${brand.description}`,
    ``,
    llmsSummary,
    ``,
    `## Apps`,
    ``,
    ...apps.map((a) => `- [${a.name}](${brand.domain}/${a.slug}): ${a.description}`),
    `- [${premium.name}](${brand.domain}/premium): ${premium.description}`,
    ``,
    `## Company`,
    ``,
    `- [Principles](${brand.domain}/principles): ${pageCopy.principles.description}`,
    `- [FAQ](${brand.domain}/faq): Cost, the six scores, offline use, privacy, devices, and the ideas behind the apps.`,
    `- [Support](${brand.domain}/support): Report a problem, suggest an idea or ask a question.`,
    `- [Privacy](${brand.domain}/privacy): ${pageCopy.privacy.description}`,
    ``,
    `## Optional`,
    ``,
    `- [Full text](${brand.domain}/llms-full.txt): Every page's content in one Markdown file.`,
    ``,
  ];
  return new Response(lines.join("\n"), { headers: { "Content-Type": "text/plain; charset=utf-8" } });
};
