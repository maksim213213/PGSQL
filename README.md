# Interview Trainer API

This TypeScript and Node.js API serves interview questions by topic and difficulty. PostgreSQL stores the question bank, answer options, and user attempts. MongoDB records activity in the `events` collection.

## Run locally

You need Node.js 24 or later and Podman with a Compose provider. Run the following in PowerShell from the project directory.

```powershell
Copy-Item .env.example .env
podman compose up -d --wait
npm.cmd ci
npm.cmd run migrate
npm.cmd run build
npm.cmd start
```

The sample configuration starts the API at `http://127.0.0.1:3000`, PostgreSQL at `127.0.0.1:5433`, and MongoDB at `127.0.0.1:27017`. To use existing databases, set `DATABASE_URL`, `MONGODB_URI`, and `MONGODB_DATABASE` in `.env` and run the npm commands. Use `npm.cmd run dev` for automatic restarts during development.

## API

Send POST bodies as JSON with `Content-Type: application/json`. Use the same `userName` across requests to associate the events with the same participant. Names are trimmed and must contain 2 to 50 characters.

| Method and path | Request parameters | Response |
| --- | --- | --- |
| `GET /topics` | — | `200` with topics, including their `id`, `slug`, and `name` |
| `GET /questions/random` | Query string with `topic`, `level`, and `userName` | `200` with a random active question and its options in position order, or `404` when there are no eligible questions |
| `POST /questions/random` | `topic`, `level`, `userName` | `200` with a random active question and its options in position order, or `404` when there are no eligible questions |
| `POST /attempts` | `questionId`, `optionId`, `userName`, optional `timeSpentMs` | `201` with the saved attempt, correctness, and explanation, or `404` when the option does not belong to the question |
| `POST /questions/:questionId/skip` | `userName` | `200` when the skip was recorded, `404` for an unknown question, or `503` if the event write could not be confirmed |

Use a topic's `slug` as `topic`. Levels are `junior`, `middle`, and `senior`. A question includes `questionId`, `topic`, `level`, `body`, `codeSnippet` (possibly `null`), and `options`. Each option has `id`, `body`, and `position`. Feedback is available after submitting an attempt. `timeSpentMs` accepts a non-negative integer within PostgreSQL's `integer` range. Omit it or send `null` when the time is unknown. The API returns invalid input as `400` and serializes PostgreSQL `bigint` attempt IDs as decimal strings.

### Open a question in a browser

Paste `http://127.0.0.1:3000/questions/random?topic=javascript&level=junior&userName=Alex` into the address bar. The browser displays the question and its options as JSON. Reload the page to draw another question. The same question can appear again.

### Example session

```powershell
$base = 'http://127.0.0.1:3000'
Invoke-RestMethod "$base/topics"

$request = @{ topic = 'javascript'; level = 'junior'; userName = 'Alex' } | ConvertTo-Json
$question = Invoke-RestMethod "$base/questions/random" -Method Post -ContentType 'application/json' -Body $request
$question
$question.options

$answer = @{ questionId = $question.questionId; optionId = $question.options[0].id; userName = 'Alex'; timeSpentMs = 1800 } | ConvertTo-Json
Invoke-RestMethod "$base/attempts" -Method Post -ContentType 'application/json' -Body $answer

$another = Invoke-RestMethod "$base/questions/random" -Method Post -ContentType 'application/json' -Body $request
$skip = @{ userName = 'Alex' } | ConvertTo-Json
Invoke-RestMethod "$base/questions/$($another.questionId)/skip" -Method Post -ContentType 'application/json' -Body $skip
```

## Database migrations

`npm.cmd run migrate` applies versioned SQL migrations. The `public` schema contains `topics`, `questions`, `answer_options`, `attempts`, and `question_level`. Migration history lives in `migration_meta.pgmigrations`. The seed includes three topics, two questions for each topic and level, four options per question, and one demo attempt. Rerunning `migrate` preserves existing rows and skips applied migration versions.

On a disposable database, `npm.cmd run migrate:down` reverts the latest migration. PostgreSQL rejects removal of seed questions that have attempts. Reverting the schema migration drops the four application tables and their data.

## Event journal

Each event has a MongoDB-generated `_id`, `type`, `userName`, a BSON date `createdAt`, and `client` with `userAgent`, `browser`, and `device`. Unavailable client values are `null`. The journal starts empty and records activity through the API.

| Event type | `payload` fields |
| --- | --- |
| `question_shown` | `questionId`, `topic`, `level` |
| `answer_submitted` | `questionId`, `attemptId`, `optionId`, `isCorrect`, `timeSpentMs` |
| `question_skipped` | `questionId`, `topic`, `level` |

The API records `answer_submitted` after the PostgreSQL insert commits. The event references the attempt by its ID. Responses report `eventRecorded: false` when the driver cannot confirm the write. A journal outage can leave gaps in the event stream while questions and attempts remain available. A retry of `POST /attempts` creates a new attempt.

To inspect the journal in the local Podman stack, run the following command.

```powershell
podman compose exec mongo mongosh interview_trainer --eval 'db.events.find().toArray()'
```
