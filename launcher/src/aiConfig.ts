/** Конфигурация ИИ-моделей и дневных лимитов (вынесена из main.ts). */
export const PAID_MODELS: string[] = [
  "ag/gemini-2.5-flash-lite",
  "ag/gemini-3.5-flash-lite",
  "cc/claude-haiku-5-5",
];
export const DAILY_PAID_LIMIT = 12;

export const MODEL_LABELS: Record<string, string> = {
  "am/laguna-xs-2.1": "Laguna XS 2.1",
  "am/nemotron-3.5-lightning-30b-a3b": "Nemotron 3.5 Lightning",
  "am/nemotron-3-nano-omni-30b-a3b-reasoning": "Nemotron 3 Nano Omni",
  "ag/gemini-2.5-flash-lite": "Gemini 2.5 Flash Lite",
  "ag/gemini-3.5-flash-lite": "Gemini 3.5 Flash Lite",
  "cc/claude-haiku-5-5": "Claude Haiku 5.5",
  "am/nemotron-3-ultra-550b-a55b": "Nemotron 3 Ultra",
  "pollinations": "GPT-6 Luna",
};

/** Бесплатные модели, которые перебирает режим «Авто». */
export const AUTO_ANY_MODELS: string[] = [
  "am/laguna-xs-2.1",
  "am/nemotron-3.5-lightning-30b-a3b",
  "am/nemotron-3-nano-omni-30b-a3b-reasoning",
];

export const FREE_AI_MODELS: string[] = [...AUTO_ANY_MODELS];

export function isPaidModel(id: string): boolean {
  return PAID_MODELS.includes(id);
}

/** Валидация значения ai_provider из ui.json. */
export function resolveAiProvider(value: unknown): string {
  if (typeof value !== "string") return "auto";
  if (value === "auto" || value === "pollinations") return value;
  return Object.prototype.hasOwnProperty.call(MODEL_LABELS, value) ? value : "auto";
}

export function paidDailyKey(d: Date): string {
  return `larpx.paid.${d.getFullYear()}-${d.getMonth() + 1}-${d.getDate()}`;
}
