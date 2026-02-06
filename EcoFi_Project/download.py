from ultralytics import YOLO
import os

# Define the path where you want to save the model
model_dir = "models"
if not os.path.exists(model_dir):
    os.makedirs(model_dir)

print("🚀 Starting YOLOv8n download...")

# This command downloads the model and saves it to the specified directory
model = YOLO("yolov8n.pt") 
model.export(format="torchscript") # Optional: verify model integrity

# Move the file to your models folder if it downloaded to root
if os.path.exists("yolov8n.pt"):
    os.rename("yolov8n.pt", os.path.join(model_dir, "yolov8n.pt"))
    print(f"✅ Model saved successfully in: {os.path.join(model_dir, 'yolov8n.pt')}")
else:
    print("❌ Download failed or file misplaced.")