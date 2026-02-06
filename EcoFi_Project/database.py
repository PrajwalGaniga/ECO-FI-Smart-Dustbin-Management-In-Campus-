from pymongo import MongoClient
from pymongo.errors import ConnectionFailure

# MongoDB Local Connection URI
# Default for local installation is mongodb://localhost:27017
MONGO_URI = "mongodb://localhost:27017"

def get_db():
    try:
        client = MongoClient(MONGO_URI, serverSelectionTimeoutMS=2000)
        # Check if connection is successful
        client.admin.command('ping')
        print("✅ MongoDB Connected Successfully!")
        
        db = client["EcoFi_DB"]
        return db
    except ConnectionFailure:
        print("❌ Could not connect to MongoDB. Is your MongoDB service running?")
        return None

# Initialize the db instance
db = get_db()