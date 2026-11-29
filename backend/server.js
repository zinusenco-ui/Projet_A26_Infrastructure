
const http = require("http");
const { Pool } = require("pg");

const pool = new Pool({
    host: "database",
    port: 5432,
    database: "portail",
    user: "portail_user",
    password: process.env.DB_PASSWORD
});

const server = http.createServer(async (req, res) => {
    res.setHeader("Content-Type", "application/json");

    if (req.url === "/api/health") {
        return res.end(JSON.stringify({
            status: "OK",
            message: "Educational API is running"
        }));
    }

    if (req.url === "/api/courses") {
        try {
            const result = await pool.query(
                "SELECT id, title FROM courses ORDER BY id"
            );

            return res.end(JSON.stringify(result.rows));
        } catch (error) {
            res.statusCode = 500;
            return res.end(JSON.stringify({
                error: "Could not retrieve courses"
            }));
        }
    }

    res.statusCode = 404;
    res.end(JSON.stringify({
        error: "Route not found"
    }));
});

server.listen(3000, "0.0.0.0", () => {
    console.log("API listening on port 3000");
});
