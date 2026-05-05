// PATH: functions/index.js
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { VertexAI } = require("@google-cloud/vertexai");

const vertexAI = new VertexAI({
  project: 'ultreia-ai',
  location: 'us-central1'
});

exports.mejorarCronista = onCall({ 
  region: "europe-west1", 
  cors: true
}, async (request) => {
  try {
    const texto = request.data.texto;
    if (!texto) throw new HttpsError("invalid-argument", "Texto vacío.");

    // Este es el nombre interno real de Vertex para el modelo que sale en tu foto
    const model = vertexAI.getGenerativeModel({
      model: 'gemini-1.5-pro-001', 
    });

    const result = await model.generateContent(texto);
    const response = await result.response;
    const textoFinal = response.candidates[0].content.parts[0].text;

    return { resultado: textoFinal.trim() };

  } catch (error) {
    // IMPORTANTE: Este console.log aparecerá en tu terminal de Firebase
    // Nos dirá el error REAL (no el genérico)
    console.error("DEBUG_REAL:", error);
    throw new HttpsError("internal", error.message || "Error desconocido");
  }
});