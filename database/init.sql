
CREATE TABLE IF NOT EXISTS courses (
    id SERIAL PRIMARY KEY,
    title VARCHAR(150) NOT NULL,
    description TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

INSERT INTO courses (title, description)
VALUES
    ('Introduction to Programming', 'Learn programming fundamentals.'),
    ('Computer Networks', 'Learn networking concepts.'),
    ('Database Management', 'Learn relational database management.')
;
