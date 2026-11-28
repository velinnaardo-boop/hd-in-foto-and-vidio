#!/usr/bin/env bash
# language: Bash, file: build.sh
set -Eeuo pipefail

ROOT="$(pwd)/maxhd-upscaler"
PKG="com.js.maxhd"
PKG_DIR="$ROOT/app/src/main/java/com/js/maxhd"
RES_DIR="$ROOT/app/src/main/res"

mkdir -p "$PKG_DIR" "$RES_DIR/values"
cd "$ROOT"

cat > settings.gradle.kts <<'EOF'
pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }
dependencyResolutionManagement { repositories { google(); mavenCentral() } }
rootProject.name = "maxhd"
include(":app")
EOF

cat > build.gradle.kts <<'EOF'
plugins {
    id("com.android.application") version "8.5.2" apply false
    id("org.jetbrains.kotlin.android") version "1.9.24" apply false
}
EOF

cat > app/build.gradle.kts <<'EOF'
plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}
android {
    namespace = "com.js.maxhd"
    compileSdk = 34
    defaultConfig {
        applicationId = "com.js.maxhd"
        minSdk = 26
        targetSdk = 34
        versionCode = 1
        versionName = "1.0"
    }
    buildTypes { release { isMinifyEnabled = false } }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
}
dependencies {
    implementation("androidx.core:core-ktx:1.13.1")
    implementation("androidx.appcompat:appcompat:1.7.0")
    implementation("com.google.android.material:material:1.12.0")
}
EOF

cat > app/src/main/AndroidManifest.xml <<'EOF'
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.READ_MEDIA_IMAGES" />
    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="28" />
    
    <application
        android:allowBackup="true"
        android:label="MaxHD Upscaler"
        android:theme="@style/Theme.Material.NoActionBar">
        
        <activity android:name=".MainActivity" android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
    </application>
</manifest>
EOF

cat > "$RES_DIR/values/strings.xml" <<'EOF'
<resources><string name="app_name">MaxHD Upscaler</string></resources>
EOF

cat > "$PKG_DIR/MainActivity.kt" <<'EOF'
package com.js.maxhd

import android.app.Activity
import android.content.Intent
import android.graphics.*
import android.net.Uri
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import android.widget.Button
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AppCompatActivity
import java.io.File
import java.io.FileOutputStream

class MainActivity : AppCompatActivity() {

    private lateinit var imageView: ImageView
    private lateinit var tvStatus: TextView
    private var selectedUri: Uri? = null

    private val pickImage = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
        if (result.resultCode == Activity.RESULT_OK) {
            result.data?.data?.let { uri ->
                selectedUri = uri
                imageView.setImageURI(uri)
                tvStatus.text = "Foto terpilih. Siap di-upscale."
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(32, 32, 32, 32)
            setBackgroundColor(Color.BLACK)
        }

        val title = TextView(this).apply {
            text = "MaxHD Upscaler (4K)"
            setTextColor(Color.WHITE)
            textSize = 24f
            setPadding(0, 0, 0, 32)
        }

        imageView = ImageView(this).apply {
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                800
            )
            setBackgroundColor(Color.DKGRAY)
            scaleType = ImageView.ScaleType.FIT_CENTER
        }

        tvStatus = TextView(this).apply {
            text = "Pilih foto dulu..."
            setTextColor(Color.GREEN)
            setPadding(0, 16, 0, 32)
        }

        val btnPick = Button(this).apply {
            text = "1. Pilih Foto"
            setOnClickListener {
                val intent = Intent(Intent.ACTION_PICK, MediaStore.Images.Media.EXTERNAL_CONTENT_URI)
                pickImage.launch(intent)
            }
        }

        val btnUpscale = Button(this).apply {
            text = "2. UPSCALE KE 4K MAX"
            setBackgroundColor(Color.parseColor("#FF0055"))
            setTextColor(Color.WHITE)
            setOnClickListener {
                selectedUri?.let { uri ->
                    tvStatus.text = "Sedang memproses... (Mungkin butuh beberapa detik)"
                    Thread {
                        processUpscale(uri)
                    }.start()
                } ?: Toast.makeText(this@MainActivity, "Pilih foto dulu!", Toast.LENGTH_SHORT).show()
            }
        }

        layout.addView(title)
        layout.addView(imageView)
        layout.addView(tvStatus)
        layout.addView(btnPick)
        layout.addView(btnUpscale)
        setContentView(layout)
    }

    private fun processUpscale(uri: Uri) {
        try {
            val inputStream = contentResolver.openInputStream(uri)
            val originalBitmap = BitmapFactory.decodeStream(inputStream)
            inputStream?.close()

            if (originalBitmap == null) {
                runOnUiThread { tvStatus.text = "Gagal membaca gambar." }
                return
            }

            // Target Max 4K
            val targetWidth = 3840
            val targetHeight = (originalBitmap.height.toFloat() / originalBitmap.width * targetWidth).toInt()

            // 1. Bicubic Upscaling
            val scaledBitmap = Bitmap.createScaledBitmap(originalBitmap, targetWidth, targetHeight, true)

            // 2. Sharpening (Unsharp Mask Filter)
            val sharpenedBitmap = sharpenImage(scaledBitmap)

            // 3. Simpan ke Storage
            val fileName = "MaxHD_${System.currentTimeMillis()}.jpg"
            val storageDir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES)
            val file = File(storageDir, fileName)
            
            val outputStream = FileOutputStream(file)
            sharpenedBitmap.compress(Bitmap.CompressFormat.JPEG, 100, outputStream)
            outputStream.flush()
            outputStream.close()

            runOnUiThread {
                imageView.setImageBitmap(sharpenedBitmap)
                tvStatus.text = "SUKSES! Tersimpan di Galeri:\n$fileName"
                Toast.makeText(this, "Foto HD Berhasil Disimpan!", Toast.LENGTH_LONG).show()
            }

        } catch (e: Exception) {
            runOnUiThread { tvStatus.text = "Error: ${e.message}" }
        }
    }

    private fun sharpenImage(source: Bitmap): Bitmap {
        val width = source.width
        val height = source.height
        val result = Bitmap.createBitmap(width, height, source.config ?: Bitmap.Config.ARGB_8888)
        
        val canvas = Canvas(result)
        val paint = Paint()
        
        // Matriks penajaman (Unsharp Mask)
        val sharpenMatrix = floatArrayOf(
             0f, -1f,  0f,
            -1f,  5f, -1f,
             0f, -1f,  0f
        )
        
        val colorMatrix = ColorMatrix()
        colorMatrix.set(sharpenMatrix)
        
        paint.colorFilter = ColorMatrixColorFilter(colorMatrix)
        canvas.drawBitmap(source, 0f, 0f, paint)
        
        return result
    }
}
EOF

# Build & Sign
gradle wrapper --gradle-version 8.7 >/dev/null 2>&1 || true
./gradlew assembleRelease --no-daemon || gradle assembleRelease --no-daemon

APK="$ROOT/app/build/outputs/apk/release/app-release-unsigned.apk"
if [ -f "$APK" ]; then
  keytool -genkeypair -v -keystore debug.keystore -keyalg RSA -keysize 2048 -validity 10000 -alias k -storepass android -keypass android -dname "CN=Debug" >/dev/null 2>&1
  "${ANDROID_HOME}/build-tools/34.0.0/apksigner" sign --ks debug.keystore --ks-pass pass:android --key-pass pass:android --ks-key-alias k --out "$ROOT/app/build/outputs/apk/release/app-release-signed.apk" "$APK"
fi
