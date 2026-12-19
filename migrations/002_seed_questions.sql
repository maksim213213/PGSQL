-- Up Migration

INSERT INTO public.topics (slug, name)
VALUES ('javascript', 'JavaScript'), ('nodejs', 'Node.js'), ('postgresql', 'PostgreSQL');

WITH bank (topic, level, body, code_snippet, explanation, options, correct_position) AS (
    VALUES
        ('javascript', 'junior', 'What does this code print?',
         'console.log(typeof null);',
         'For historical compatibility, typeof null returns the string "object".',
         ARRAY['"null"', '"object"', '"undefined"', '"boolean"'], 2),
        ('javascript', 'junior', 'What happens when push() is called on an array declared with const?',
         NULL,
         'const prevents reassignment of the variable. The referenced array can still be mutated.',
         ARRAY['The array changes only in strict mode', 'A new array is returned', 'The existing array is modified', 'A TypeError is thrown'], 3),
        ('javascript', 'middle', 'In what order are the messages printed?',
         $$console.log('A');
Promise.resolve().then(() => console.log('B'));
setTimeout(() => console.log('C'), 0);
console.log('D');$$,
         'Synchronous code runs first. The promise callback is a microtask and runs before the timer callback.',
         ARRAY['A, B, C, D', 'A, D, B, C', 'A, D, C, B', 'A, C, D, B'], 2),
        ('javascript', 'middle', 'What does this closure print?',
         $$function counter() {
  let count = 0;
  return () => ++count;
}
const next = counter();
console.log(next(), next());$$,
         'Both calls use the same captured count variable. Each call increments it before returning.',
         ARRAY['0 0', '0 1', '1 1', '1 2'], 4),
        ('javascript', 'senior', 'Can two proxies for the same target be distinct keys in a WeakMap?',
         NULL,
         'Each proxy is a distinct object, so it has its own identity as a WeakMap key.',
         ARRAY['Yes, each proxy has a distinct identity', 'No, the key is always the target', 'Only if they use different handlers', 'Only if the target is frozen'], 1),
        ('javascript', 'senior', 'What happens when b.mjs reads a in this module cycle?',
         $$// a.mjs (entry point)
import './b.mjs';
export const a = 1;

// b.mjs
import { a } from './a.mjs';
console.log(a);$$,
         'b.mjs evaluates before a.mjs initializes its const export. Reading the live binding in its temporal dead zone throws a ReferenceError.',
         ARRAY['It prints 1', 'It prints undefined', 'It throws ReferenceError', 'It throws SyntaxError'], 3),
        ('nodejs', 'junior', 'Which built-in module provides readFile through a Promise-based API?',
         NULL,
         'node:fs/promises exposes Promise-based file system operations, including readFile.',
         ARRAY['node:stream', 'node:path', 'node:process', 'node:fs/promises'], 4),
        ('nodejs', 'junior', 'Where can a Node.js process read environment variables?',
         NULL,
         'Node.js exposes the process environment through process.env.',
         ARRAY['process.env', 'process.argv', 'globalThis.env', 'import.meta.env'], 1),
        ('nodejs', 'middle', 'What should a producer do when writable.write(chunk) returns false?',
         NULL,
         'The stream has accepted the chunk. Pausing further writes until drain lets the destination catch up.',
         ARRAY['Retry the same chunk immediately', 'Wait for drain before writing more', 'Close the stream', 'Resume writing on the next microtask'], 2),
        ('nodejs', 'middle', 'Which module can run CPU-intensive JavaScript in another thread?',
         NULL,
         'node:worker_threads runs JavaScript in a separate thread with its own V8 isolate.',
         ARRAY['node:events', 'node:timers', 'node:worker_threads', 'node:async_hooks'], 3),
        ('nodejs', 'senior', 'Which built-in API can carry a request ID across asynchronous calls?',
         NULL,
         'AsyncLocalStorage.run creates a context whose store is available to asynchronous operations created within that context.',
         ARRAY['AsyncLocalStorage', 'PerformanceObserver', 'BroadcastChannel', 'EventEmitter'], 1),
        ('nodejs', 'senior', 'Will Promise.all([heavySyncWork(), heavySyncWork()]) run the two calls in parallel?',
         NULL,
         'Both function calls evaluate on the calling thread before Promise.all receives the array.',
         ARRAY['Yes, Promise.all uses the worker pool', 'Yes, if the array has at most four items', 'Only when called inside an async function', 'No, the calls finish before Promise.all receives their results'], 4),
        ('postgresql', 'junior', 'Which condition selects rows where code_snippet is missing?',
         NULL,
         'IS NULL checks for the absence of a value. Comparing a value with = NULL produces unknown.',
         ARRAY['code_snippet = NULL', 'code_snippet IS NULL', $$code_snippet = ''$$, 'code_snippet != NULL'], 2),
        ('postgresql', 'junior', 'Which clause controls the order of rows in a query result?',
         NULL,
         'Use ORDER BY to request a particular order. A query without it has no guaranteed output order.',
         ARRAY['GROUP BY', 'WHERE', 'ORDER BY', 'HAVING'], 3),
        ('postgresql', 'middle', 'What does COUNT(code_snippet) count when some snippets are NULL?',
         NULL,
         'COUNT(expression) counts rows whose expression result is non-NULL. COUNT(*) counts all rows.',
         ARRAY['Distinct snippets', 'All rows', 'Only rows with NULL snippets', 'Rows with non-NULL snippets'], 4),
        ('postgresql', 'middle', 'What does ON DELETE CASCADE do when a referenced parent row is deleted?',
         NULL,
         'PostgreSQL deletes the referencing rows as part of the same operation.',
         ARRAY['Deletes the referencing rows', 'Sets the referencing columns to NULL', 'Rejects the parent delete', 'Keeps the referencing rows unchanged'], 1),
        ('postgresql', 'senior', 'At READ COMMITTED, can two successive SELECT statements see different committed data?',
         NULL,
         'Each SELECT takes a new snapshot at the start of the statement, so commits between the statements can become visible.',
         ARRAY['No, the first snapshot is reused', 'Only if the transaction writes data first', 'Yes, each SELECT starts with a new snapshot', 'Only after the transaction ends'], 3),
        ('postgresql', 'senior', 'Why reference (option_id, question_id) in a single composite foreign key?',
         NULL,
         'The database checks that the pair identifies one option row. Two separate foreign keys could accept an option that belongs to another question.',
         ARRAY['To allow optional question IDs', 'To verify that the option belongs to the question', 'To auto-generate the option ID', 'To remove the need for a unique key'], 2)
), inserted_questions AS (
    INSERT INTO public.questions (topic_id, level, body, code_snippet, explanation)
    SELECT t.id, b.level::public.question_level, b.body, b.code_snippet, b.explanation
    FROM bank AS b
    JOIN public.topics AS t ON t.slug = b.topic
    RETURNING id, topic_id, level, body
)
INSERT INTO public.answer_options (question_id, body, is_correct, position)
SELECT q.id, option.body, option.position = b.correct_position, option.position::smallint
FROM inserted_questions AS q
JOIN public.topics AS t ON t.id = q.topic_id
JOIN bank AS b ON b.topic = t.slug AND b.level::public.question_level = q.level AND b.body = q.body
CROSS JOIN LATERAL unnest(b.options) WITH ORDINALITY AS option(body, position);

INSERT INTO public.attempts (question_id, selected_option_id, user_name, time_spent_ms, answered_at)
SELECT q.id, o.id, 'Demo Candidate', 1800, TIMESTAMPTZ '2000-01-01 00:00:00+00'
FROM public.questions AS q
JOIN public.topics AS t ON t.id = q.topic_id
JOIN public.answer_options AS o ON o.question_id = q.id
WHERE t.slug = 'javascript'
  AND q.level = 'junior'
  AND q.body = 'What does this code print?'
  AND o.position = 2;

-- Down Migration

DELETE FROM public.attempts AS a
USING public.questions AS q, public.topics AS t, public.answer_options AS o
WHERE a.user_name = 'Demo Candidate'
  AND a.time_spent_ms = 1800
  AND a.answered_at = TIMESTAMPTZ '2000-01-01 00:00:00+00'
  AND a.question_id = q.id
  AND q.topic_id = t.id
  AND t.slug = 'javascript'
  AND q.level = 'junior'
  AND q.body = 'What does this code print?'
  AND a.selected_option_id = o.id
  AND o.position = 2;

DELETE FROM public.questions AS q
USING public.topics AS t
WHERE q.topic_id = t.id
  AND (t.slug, q.level, q.body) IN (
    ('javascript', 'junior', 'What does this code print?'),
    ('javascript', 'junior', 'What happens when push() is called on an array declared with const?'),
    ('javascript', 'middle', 'In what order are the messages printed?'),
    ('javascript', 'middle', 'What does this closure print?'),
    ('javascript', 'senior', 'Can two proxies for the same target be distinct keys in a WeakMap?'),
    ('javascript', 'senior', 'What happens when b.mjs reads a in this module cycle?'),
    ('nodejs', 'junior', 'Which built-in module provides readFile through a Promise-based API?'),
    ('nodejs', 'junior', 'Where can a Node.js process read environment variables?'),
    ('nodejs', 'middle', 'What should a producer do when writable.write(chunk) returns false?'),
    ('nodejs', 'middle', 'Which module can run CPU-intensive JavaScript in another thread?'),
    ('nodejs', 'senior', 'Which built-in API can carry a request ID across asynchronous calls?'),
    ('nodejs', 'senior', 'Will Promise.all([heavySyncWork(), heavySyncWork()]) run the two calls in parallel?'),
    ('postgresql', 'junior', 'Which condition selects rows where code_snippet is missing?'),
    ('postgresql', 'junior', 'Which clause controls the order of rows in a query result?'),
    ('postgresql', 'middle', 'What does COUNT(code_snippet) count when some snippets are NULL?'),
    ('postgresql', 'middle', 'What does ON DELETE CASCADE do when a referenced parent row is deleted?'),
    ('postgresql', 'senior', 'At READ COMMITTED, can two successive SELECT statements see different committed data?'),
    ('postgresql', 'senior', 'Why reference (option_id, question_id) in a single composite foreign key?')
);

DELETE FROM public.topics AS t
WHERE (t.slug, t.name) IN (('javascript', 'JavaScript'), ('nodejs', 'Node.js'), ('postgresql', 'PostgreSQL'))
  AND NOT EXISTS (SELECT 1 FROM public.questions AS q WHERE q.topic_id = t.id);
