
const coursesContainer = document.getElementById("courses");

async function loadCourses() {
    try {
        const response = await fetch("/api/courses");

        if (!response.ok) {
            throw new Error("Erreur lors du chargement des cours");
        }

        const courses = await response.json();

        coursesContainer.innerHTML = "";

        courses.forEach(course => {
            const card = document.createElement("article");
            card.classList.add("course-card");

            const title = document.createElement("h3");
            title.textContent = course.title;

            card.appendChild(title);
            coursesContainer.appendChild(card);
        });

    } catch (error) {
        coursesContainer.textContent =
            "Impossible de charger les cours. Veuillez réessayer.";
        console.error(error);
    }
}

loadCourses();
