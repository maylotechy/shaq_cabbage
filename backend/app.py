import os
import cv2
import numpy as np
import joblib
from flask import Flask, request, jsonify
from flask_cors import CORS
from skimage.feature import graycomatrix, graycoprops, local_binary_pattern
from skimage.filters import gabor_kernel
from scipy import ndimage as ndi
from groq import Groq
from dotenv import load_dotenv

# Load environment variables
load_dotenv()

app = Flask(__name__)
CORS(app)

# --- CONFIGURATION ---
MODEL_PATH = 'models/svm_model_44.pkl'
SCALER_PATH = 'models/feature_scaler_44.pkl'
CONFIDENCE_THRESHOLD = 0.70
GROQ_API_KEY = os.getenv("GROQ_API_KEY")
GROQ_MODEL = "llama-3.3-70b-versatile"

# Disease Classes
CLASSES = ['Early_Alternaria_Leaf_Spot', 'Early_Black_Rot', 'Healthy', 'Late_Alternaria_Leaf_Spot', 'Late_Black_Rot']

# Static Fallback Treatments (Formatted as Step-by-Step bullets)
STATIC_TREATMENTS = {
    'Early_Alternaria_Leaf_Spot': "• Apply fungicides (chlorothalonil/mancozeb).\n• Rotate crops annually.\n• Space plants for airflow.",
    'Early_Black_Rot': "• Spray copper-based bactericides.\n• Remove/burn infected leaves.\n• Avoid overhead irrigation.",
    'Healthy': "• Monitor leaves weekly.\n• Maintain balanced N-P-K fertilization.\n• Ensure consistent watering.",
    'Late_Alternaria_Leaf_Spot': "• Use high-pressure fungicide coverage.\n• Clear all harvest residues.\n• Mulch to prevent soil splash.",
    'Late_Black_Rot': "• Destroy infected plants immediately.\n• Sanitize all garden tools.\n• Use certified disease-free seeds."
}

# --- MODEL LOADING ---
model = None
scaler = None

def load_models():
    global model, scaler
    try:
        if os.path.exists(MODEL_PATH) and os.path.exists(SCALER_PATH):
            model = joblib.load(MODEL_PATH)
            scaler = joblib.load(SCALER_PATH)
            print("Models loaded successfully.")
        else:
            print(f"Warning: Model files not found at {MODEL_PATH} or {SCALER_PATH}")
    except Exception as e:
        print(f"Error loading models: {e}")

load_models()

# --- FEATURE EXTRACTION (REQUIRED PIPELINE) ---
def extract_advanced_features(img_bytes):
    # Decode image from HTTP request
    img = cv2.imdecode(np.frombuffer(img_bytes, np.uint8), cv2.IMREAD_COLOR)
    if img is None:
        return None
        
    img = cv2.resize(img, (224, 224))
    img = cv2.GaussianBlur(img, (5, 5), 0)

    features = []
    
    # Convert to Grayscale for texture analysis
    gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
    
    # 1. RGB Mean & Std (6 features)
    features.extend([np.mean(img[:,:,i]) for i in range(3)] + [np.std(img[:,:,i]) for i in range(3)])
    
    # 2. HSV Mean & Std (6 features)
    hsv = cv2.cvtColor(img, cv2.COLOR_BGR2HSV)
    features.extend([np.mean(hsv[:,:,i]) for i in range(3)] + [np.std(hsv[:,:,i]) for i in range(3)])
    
    # 3. Greenness Index (1 feature)
    b, g, r = cv2.split(img.astype(np.float32) / 255.0)
    features.append(np.mean(2 * g - r - b))
    
    # 4. GLCM Texture (2 features)
    glcm = graycomatrix(gray, distances=[5], angles=[0], levels=256, symmetric=True, normed=True)
    features.extend([graycoprops(glcm, 'contrast')[0,0], graycoprops(glcm, 'homogeneity')[0,0]])
    
    # 5. Local Binary Pattern - LBP (26 features)
    radius, n_points = 3, 24
    lbp = local_binary_pattern(gray, n_points, radius, method='uniform')
    (hist, _) = np.histogram(lbp.ravel(), bins=np.arange(0, n_points + 3), range=(0, n_points + 2))
    features.extend(hist.astype("float") / (hist.sum() + 1e-6))
    
    # 6. Gabor Filters (2 features)
    kernel = np.real(gabor_kernel(frequency=0.1, theta=np.pi/4))
    filtered = ndi.convolve(gray, kernel, mode='wrap')
    features.extend([np.mean(filtered), np.var(filtered)])
    
    # 7. Canny Edges (1 feature)
    features.append(np.mean(cv2.Canny(gray, 100, 200)) / 255.0)
    
    # Return exactly 44 features, reshaped for a single prediction
    return np.array(features).reshape(1, -1)

# --- GROQ INTEGRATION ---
def get_llm_recommendation(disease):
    if not GROQ_API_KEY:
        return STATIC_TREATMENTS.get(disease, "Consult an agricultural expert.")

    try:
        client = Groq(api_key=GROQ_API_KEY)
        prompt = (
            f"The cabbage plant is diagnosed with {disease.replace('_', ' ')}. "
            "Provide a brief, concise, step-by-step agricultural treatment recommendation. "
            "Use bullet points (•) and keep it to 3-4 steps max."
        )
        
        chat_completion = client.chat.completions.create(
            messages=[{"role": "user", "content": prompt}],
            model=GROQ_MODEL,
            max_tokens=150
        )
        return chat_completion.choices[0].message.content.strip()
    except Exception as e:
        print(f"Groq API Error: {e}")
        return STATIC_TREATMENTS.get(disease, "Consult an agricultural expert.")

# --- ROUTES ---
@app.route('/api/ping', methods=['GET'])
def ping():
    return jsonify({'message': 'pong'}), 200

@app.route('/predict', methods=['POST'])
def predict():
    if model is None or scaler is None:
        return jsonify({'error': 'Model files missing on server. Please upload models to backend/models/.'}), 500

    if 'image' not in request.files:
        return jsonify({'error': 'No image provided'}), 400

    file = request.files['image']
    img_bytes = file.read()

    try:
        # Extract features
        features = extract_advanced_features(img_bytes)
        if features is None:
            return jsonify({'error': 'Invalid image format'}), 400

        # Scale features
        scaled_features = scaler.transform(features)

        # Predict
        probs = model.predict_proba(scaled_features)[0]
        max_prob = np.max(probs)
        class_idx = np.argmax(probs)
        disease = CLASSES[class_idx]

        # Confidence Threshold Check
        if max_prob < CONFIDENCE_THRESHOLD:
            return jsonify({
                'disease': 'Unknown Disease',
                'confidence': float(max_prob),
                'treatment': "Please take a clearer picture of the cabbage leaf for better detection."
            })

        # Get Treatment Recommendation
        treatment = get_llm_recommendation(disease)

        return jsonify({
            'disease': disease,
            'confidence': float(max_prob),
            'treatment': treatment
        })

    except Exception as e:
        return jsonify({'error': str(e)}), 500

@app.route('/status', methods=['GET'])
def status():
    return jsonify({
        'model_loaded': model is not None,
        'scaler_loaded': scaler is not None,
        'classes': CLASSES
    })

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5000, debug=True)
