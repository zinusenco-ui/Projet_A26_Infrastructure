const http = require("http");
const { Pool } = require("pg");
const client = require("prom-client");

const pool = new Pool({
    host: "database",
    port: 5432,
    database: "portail",
    user: "portail_user",
    password: process.env.DB_PASSWORD
});

// ----- Metriques Prometheus -----
// Exposees sur /metrics (reseau monitoring seulement : nginx ne relaie que /api/)
const register = new client.Registry();
client.collectDefaultMetrics({ register });

const httpRequests = new client.Counter({
    name: "http_requests_total",
    help: "Nombre de requetes HTTP traitees par l'API",
    labelNames: ["method", "route", "status"],
    registers: [register]
});

const httpDuration = new client.Histogram({
    name: "http_request_duration_seconds",
    help: "Duree des requetes HTTP de l'API",
    labelNames: ["method", "route"],
    buckets: [0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5],
    registers: [register]
});

const dbUp = new client.Gauge({
    name: "api_database_up",
    help: "1 si la derniere requete a PostgreSQL a reussi, 0 sinon",
    registers: [register]
});

// Routes connues seulement : evite une serie par URL inconnue
const KNOWN_ROUTES = new Set(["/api/health", "/api/courses", "/metrics"]);

function routeLabel(url) {
    const path = (url || "").split("?")[0];
    return KNOWN_ROUTES.has(path) ? path : "other";
}

async function handle(req, res) {
    const path = (req.url || "").split("?")[0];

    if (path === "/metrics") {
        res.setHeader("Content-Type", register.contentType);
        return res.end(await register.metrics());
    }

    res.setHeader("Content-Type", "application/json");

    if (path === "/api/health") {
        return res.end(JSON.stringify({
            status: "OK",
            message: "Educational API is running"
        }));
    }

    if (path === "/api/courses") {
        try {
            const result = await pool.query(
                "SELECT id, title FROM courses ORDER BY id"
            );
            dbUp.set(1);

            return res.end(JSON.stringify(result.rows));
        } catch (error) {
            dbUp.set(0);
            console.error("Database error:", error.message);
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
}

const server = http.createServer(async (req, res) => {
    const route = routeLabel(req.url);
    const endTimer = httpDuration.startTimer({ method: req.method, route });

    res.on("finish", () => {
        endTimer();
        httpRequests.inc({ method: req.method, route, status: String(res.statusCode) });
    });

    try {
        await handle(req, res);
    } catch (error) {
        console.error("Unexpected error:", error);
        if (!res.headersSent) {
            res.statusCode = 500;
        }
        res.end();
    }
});

server.listen(3000, "0.0.0.0", () => {
    console.log("API listening on port 3000");
});
