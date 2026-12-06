/* -*- Mode: C; tab-width: 4; indent-tabs-mode: nil; c-basic-offset: 4 -*- */

/* Copyright (C) 2018-2025 Hans Petter Jansson
 *
 * This file is part of Chafa, a program that shows pictures on text terminals.
 *
 * Chafa is free software: you can redistribute it and/or modify
 * it under the terms of the GNU Lesser General Public License as published
 * by the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * Chafa is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU Lesser General Public License for more details.
 *
 * You should have received a copy of the GNU Lesser General Public License
 * along with Chafa.  If not, see <http://www.gnu.org/licenses/>. */

#include "config.h"
#include <stdio.h>
#include <stdlib.h>

#include <fcntl.h>
#include <unistd.h>

#ifndef G_OS_WIN32
# include <sys/file.h>
#endif

#include <chafa.h>
#include "chicle-placement-counter.h"

#define BUF_SIZE 32

struct ChiclePlacementCounter
{
    GMutex mutex;
    gchar *state_path;
    gchar *lock_path;
    guint max_id;
    guint next_id;
    gboolean explicit_ids;
};

static gchar *
build_state_path (void)
{
    return g_build_path (G_DIR_SEPARATOR_S,
                         g_get_user_cache_dir (), "chafa", "placement-id",
                         NULL);
}

static void
ensure_id_storage (const gchar *state_path)
{
    gchar *dir_path = g_path_get_dirname (state_path);
    g_mkdir_with_parents (dir_path, 0750);
    g_free (dir_path);
}

static guint
read_stored_id (ChiclePlacementCounter *counter)
{
    gchar *buf = NULL;
    gsize length = 0;
    guint id = 0;

    if (g_file_get_contents (counter->state_path, &buf, &length, NULL)
        && buf && length > 0)
    {
        id = (guint) strtoul (buf, NULL, 10);
        g_free (buf);
    }

    if (id > counter->max_id)
        id = counter->max_id;

    return id;
}

static void
write_stored_id (ChiclePlacementCounter *counter, guint id)
{
    gchar buf [BUF_SIZE];

    snprintf (buf, sizeof (buf), "%u\n", id);
    g_file_set_contents (counter->state_path, buf, -1, NULL);
}

static ChiclePlacementCounter *
counter_new (guint first_id, guint max_id, gboolean explicit_ids)
{
    ChiclePlacementCounter *counter;

    if (max_id < 1)
        max_id = 1;
    if (first_id < 1)
        first_id = 1;
    if (first_id > max_id)
        first_id = max_id;

    counter = g_new0 (ChiclePlacementCounter, 1);
    g_mutex_init (&counter->mutex);
    counter->max_id = max_id;
    counter->next_id = first_id;
    counter->explicit_ids = explicit_ids;

    if (!explicit_ids)
    {
        counter->state_path = build_state_path ();
        counter->lock_path = g_strconcat (counter->state_path, ".lock", NULL);
        ensure_id_storage (counter->state_path);
    }

    return counter;
}

ChiclePlacementCounter *
chicle_placement_counter_new (guint max_id)
{
    return counter_new (1, max_id, FALSE);
}

ChiclePlacementCounter *
chicle_placement_counter_new_with_start (guint first_id, guint max_id)
{
    return counter_new (first_id, max_id, TRUE);
}

void
chicle_placement_counter_destroy (ChiclePlacementCounter *counter)
{
    if (!counter)
        return;

    g_mutex_clear (&counter->mutex);
    g_free (counter->state_path);
    g_free (counter->lock_path);
    g_free (counter);
}

guint
chicle_placement_counter_get_next_id (ChiclePlacementCounter *counter)
{
    guint id;

    g_return_val_if_fail (counter != NULL, 1);

    g_mutex_lock (&counter->mutex);

    if (counter->explicit_ids)
    {
        id = counter->next_id;

        if (counter->next_id >= counter->max_id)
            counter->next_id = 1;
        else
            counter->next_id++;

        g_mutex_unlock (&counter->mutex);
        return id;
    }

    if (!counter->explicit_ids)
    {
#ifndef G_OS_WIN32
        gint lock_fd = open (counter->lock_path, O_RDWR | O_CREAT, 0640);

        if (lock_fd >= 0)
        {
            if (flock (lock_fd, LOCK_EX) == 0)
            {
                guint last_id = read_stored_id (counter);

                id = last_id % counter->max_id + 1;
                write_stored_id (counter, id);

                flock (lock_fd, LOCK_UN);
            }
            else
            {
                /* The lock coordinates cooperating processes. If locking
                 * fails, use this process's rotating sequence. */
                id = counter->next_id % counter->max_id + 1;
            }

            close (lock_fd);
        }
        else
#endif
        {
            id = counter->next_id % counter->max_id + 1;
        }
    }

    counter->next_id = id;
    g_mutex_unlock (&counter->mutex);

    return id;
}
