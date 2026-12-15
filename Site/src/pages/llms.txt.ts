import type { APIRoute } from "astro";
import { brand, apps, premium, premiumPrivacy, premiumTerms, premiumDelete, llmsSummary, pageCopy } from "../content/site";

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
    `- [FAQ](${brand.domain}/faq): ${pageCopy.faq.description}`,
    `- [Support](${brand.domain}/support): Report a problem, suggest an idea or ask a question.`,
    `- [Privacy](${brand.domain}/privacy): ${pageCopy.privacy.description}`,
    `- [${premiumPrivacy.title}](${brand.domain}/premium/privacy): ${premiumPrivacy.description}`,
    `- [${premiumTerms.title}](${brand.domain}/premium/terms): ${premiumTerms.description}`,
    `- [${premiumDelete.title}](${brand.domain}/premium/delete-account): ${premiumDelete.description}`,
    ``,
    `## Optional`,
    ``,
    `- [Full text](${brand.domain}/llms-full.txt): Every page's content in one Markdown file.`,
    ``,
  ];
  return new Response(lines.join("\n"), { headers: { "Content-Type": "text/plain; charset=utf-8" } });
};
