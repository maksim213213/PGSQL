import type { MongoClient } from 'mongodb';
import UAParser from 'ua-parser-js';
import type { levels } from './postgres.ts';

interface QuestionPayload {
  questionId: number;
  topic: string;
  level: (typeof levels)[number];
}

interface AnswerPayload {
  questionId: number;
  attemptId: string;
  optionId: number;
  isCorrect: boolean;
  timeSpentMs: number | null;
}

type Activity =
  | { type: 'question_shown'; payload: QuestionPayload }
  | { type: 'answer_submitted'; payload: AnswerPayload }
  | { type: 'question_skipped'; payload: QuestionPayload };

type TrainerEvent = Activity & {
  userName: string;
  createdAt: Date;
  client: {
    userAgent: string | null;
    browser: string | null;
    device: string | null;
  };
};

export type EventWriter = (
  activity: Activity,
  userName: string,
  userAgent: string | undefined,
) => Promise<boolean>;

export function createEventWriter(mongo: MongoClient, databaseName: string): EventWriter {
  const events = mongo.db(databaseName).collection<TrainerEvent>('events');

  return async (activity, userName, userAgent) => {
    const agent = userAgent ? new UAParser(userAgent).getResult() : undefined;
    const event: TrainerEvent = {
      ...activity,
      userName,
      createdAt: new Date(),
      client: {
        userAgent: userAgent ?? null,
        browser: agent?.browser.name ?? null,
        device: agent?.device.type ?? null,
      },
    };

    try {
      await mongo.connect();
      const { acknowledged } = await events.insertOne(event);
      return acknowledged;
    } catch (error) {
      console.error('Event write failed', { type: activity.type, error });
      return false;
    }
  };
}
