import express from 'express';
import type { ErrorRequestHandler, RequestHandler } from 'express';
import type { Pool } from 'pg';
import { z } from 'zod';
import type { EventWriter } from './events.ts';
import { findQuestion, getRandomQuestion, levels, listTopics, saveAttempt } from './postgres.ts';

const userName = z.string().trim().refine((value) => {
  const length = [...value].length;
  return length >= 2 && length <= 50 && !value.includes('\0');
}, 'Use 2 to 50 characters for the user name.');

const maxInteger = 2_147_483_647;
const id = z.int().min(1).max(maxInteger);
const randomRequest = z.object({
  topic: z.string().regex(/^[a-z0-9-]+$/),
  level: z.enum(levels),
  userName,
});
const attemptRequest = z.object({
  questionId: id,
  optionId: id,
  userName,
  timeSpentMs: z.int().min(0).max(maxInteger).nullable().default(null),
});
const skipRequest = z.object({
  params: z.object({ questionId: z.string().regex(/^[0-9]+$/).transform(Number).pipe(id) }),
  body: z.object({ userName }),
});

export function createApp(db: Pool, recordEvent: EventWriter) {
  const app = express();
  app.use(express.json({ limit: '16kb' }));

  app.get('/topics', async (_req, res) => {
    res.json(await listTopics(db));
  });

  const serveRandomQuestion: RequestHandler = async (req, res) => {
    res.set('Cache-Control', 'no-store');
    const { userName, topic, level } = randomRequest.parse(req.method === 'POST' ? req.body : req.query);
    const question = await getRandomQuestion(db, topic, level);
    if (!question) {
      res.status(404).json({ error: 'No active question found for this topic and level.' });
      return;
    }

    const eventRecorded = await recordEvent({
      type: 'question_shown',
      payload: { questionId: question.questionId, topic: question.topic, level: question.level },
    }, userName, req.get('user-agent'));
    res.json({ ...question, eventRecorded });
  };

  app.route('/questions/random').get(serveRandomQuestion).post(serveRandomQuestion);

  app.post('/attempts', async (req, res) => {
    const input = attemptRequest.parse(req.body);
    const attempt = await saveAttempt(db, input);
    if (!attempt) {
      res.status(404).json({ error: 'The answer option was not found for this question.' });
      return;
    }

    const { questionId, attemptId, optionId, isCorrect, timeSpentMs } = attempt;
    const eventRecorded = await recordEvent({
      type: 'answer_submitted',
      payload: { questionId, attemptId, optionId, isCorrect, timeSpentMs },
    }, input.userName, req.get('user-agent'));
    res.status(201).json({ ...attempt, eventRecorded });
  });

  app.post('/questions/:questionId/skip', async (req, res) => {
    const { params: { questionId }, body: { userName } } = skipRequest.parse({
      params: req.params,
      body: req.body,
    });
    const question = await findQuestion(db, questionId);
    if (!question) {
      res.status(404).json({ error: 'Question not found.' });
      return;
    }

    const eventRecorded = await recordEvent({
      type: 'question_skipped',
      payload: question,
    }, userName, req.get('user-agent'));
    res.status(eventRecorded ? 200 : 503).json({ questionId, eventRecorded });
  });

  app.use((_req, res) => {
    res.status(404).json({ error: 'Endpoint not found.' });
  });

  const handleError: ErrorRequestHandler = (error, _req, res, next) => {
    if (res.headersSent) {
      next(error);
      return;
    }
    if (error instanceof z.ZodError) {
      const details = error.issues.map(({ path, message }) => ({ path: path.join('.'), message }));
      res.status(400).json({ error: 'Invalid request.', details });
      return;
    }
    if (error.status === 400 || error.status === 413 || error.status === 415) {
      res.status(error.status).json({ error: 'Invalid JSON body, unsupported encoding, or body too large.' });
      return;
    }

    console.error('Request failed', error);
    res.status(500).json({ error: 'Internal server error.' });
  };

  app.use(handleError);
  return app;
}
