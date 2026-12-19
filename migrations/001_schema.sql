-- Up Migration

CREATE TYPE public.question_level AS ENUM ('junior', 'middle', 'senior');

CREATE TABLE public.topics (
    id smallint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    slug text NOT NULL UNIQUE CHECK (slug COLLATE "C" ~ '^[a-z0-9-]+$'),
    name text NOT NULL UNIQUE,
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.questions (
    id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    topic_id smallint NOT NULL REFERENCES public.topics (id) ON DELETE RESTRICT,
    level public.question_level NOT NULL,
    body text NOT NULL CHECK (char_length(body) >= 10),
    code_snippet text,
    explanation text NOT NULL,
    is_active boolean NOT NULL DEFAULT true,
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.answer_options (
    id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    question_id integer NOT NULL REFERENCES public.questions (id) ON DELETE CASCADE,
    body text NOT NULL,
    is_correct boolean NOT NULL DEFAULT false,
    position smallint NOT NULL CHECK (position > 0),
    UNIQUE (question_id, position),
    UNIQUE (id, question_id)
);

CREATE TABLE public.attempts (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    question_id integer NOT NULL REFERENCES public.questions (id) ON DELETE RESTRICT,
    selected_option_id integer NOT NULL,
    user_name text NOT NULL CHECK (char_length(user_name) BETWEEN 2 AND 50),
    time_spent_ms integer CHECK (time_spent_ms >= 0),
    answered_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT attempts_selected_option_fk
        FOREIGN KEY (selected_option_id, question_id)
        REFERENCES public.answer_options (id, question_id)
);

CREATE INDEX questions_topic_level_idx ON public.questions (topic_id, level);
CREATE INDEX attempts_question_option_idx ON public.attempts (question_id, selected_option_id);

-- Down Migration

DROP TABLE public.attempts;
DROP TABLE public.answer_options;
DROP TABLE public.questions;
DROP TABLE public.topics;
DROP TYPE public.question_level;
