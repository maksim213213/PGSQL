import type { Pool } from 'pg';

export const levels = ['junior', 'middle', 'senior'] as const;
type Level = (typeof levels)[number];

interface Topic {
  id: number;
  slug: string;
  name: string;
}

interface QuestionReference {
  questionId: number;
  topic: string;
  level: Level;
}

interface Option {
  id: number;
  body: string;
  position: number;
}

interface Question extends QuestionReference {
  body: string;
  codeSnippet: string | null;
  options: Option[];
}

interface AttemptInput {
  questionId: number;
  optionId: number;
  userName: string;
  timeSpentMs: number | null;
}

interface Attempt extends Omit<AttemptInput, 'userName'> {
  attemptId: string;
  isCorrect: boolean;
  explanation: string;
  answeredAt: Date;
}

export async function listTopics(db: Pool): Promise<Topic[]> {
  const { rows } = await db.query<Topic>(`
    SELECT id, slug, name FROM public.topics ORDER BY name
  `);
  return rows;
}

export async function getRandomQuestion(db: Pool, topic: string, level: Level) {
  const { rows } = await db.query<Question>(`
    WITH picked AS (
      SELECT q.id, t.slug, q.level, q.body, q.code_snippet
      FROM public.questions AS q
      JOIN public.topics AS t ON t.id = q.topic_id
      WHERE t.slug = $1 AND q.level = $2 AND q.is_active
        AND EXISTS (SELECT 1 FROM public.answer_options AS o WHERE o.question_id = q.id)
      ORDER BY random()
      LIMIT 1
    )
    SELECT p.id AS "questionId", p.slug AS topic, p.level, p.body,
           p.code_snippet AS "codeSnippet",
           jsonb_agg(
             jsonb_build_object('id', o.id, 'body', o.body, 'position', o.position)
             ORDER BY o.position
           ) AS options
    FROM picked AS p
    JOIN public.answer_options AS o ON o.question_id = p.id
    GROUP BY p.id, p.slug, p.level, p.body, p.code_snippet
  `, [topic, level]);
  return rows[0];
}

export async function findQuestion(db: Pool, questionId: number) {
  const { rows } = await db.query<QuestionReference>(`
    SELECT q.id AS "questionId", t.slug AS topic, q.level
    FROM public.questions AS q
    JOIN public.topics AS t ON t.id = q.topic_id
    WHERE q.id = $1
  `, [questionId]);
  return rows[0];
}

export async function saveAttempt(db: Pool, input: AttemptInput) {
  const { rows } = await db.query<Attempt>(`
    WITH selected AS (
      SELECT q.id AS question_id, o.id AS option_id, o.is_correct, q.explanation
      FROM public.questions AS q
      JOIN public.answer_options AS o ON o.question_id = q.id
      WHERE q.id = $1 AND o.id = $2
    ), saved AS (
      INSERT INTO public.attempts (question_id, selected_option_id, user_name, time_spent_ms)
      SELECT question_id, option_id, $3, $4 FROM selected
      RETURNING id, question_id, selected_option_id, time_spent_ms, answered_at
    )
    SELECT s.id::text AS "attemptId", s.question_id AS "questionId",
           s.selected_option_id AS "optionId", r.is_correct AS "isCorrect",
           r.explanation, s.time_spent_ms AS "timeSpentMs", s.answered_at AS "answeredAt"
    FROM saved AS s
    CROSS JOIN selected AS r
  `, [input.questionId, input.optionId, input.userName, input.timeSpentMs]);
  return rows[0];
}
