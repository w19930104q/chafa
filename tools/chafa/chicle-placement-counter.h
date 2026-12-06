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
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU Lesser General Public License
 * along with Chafa.  If not, see <http://www.gnu.org/licenses/>. */

#ifndef __CHICLE_PLACEMENT_COUNTER_H__
#define __CHICLE_PLACEMENT_COUNTER_H__

#include <glib.h>

G_BEGIN_DECLS

typedef struct ChiclePlacementCounter ChiclePlacementCounter;

/* Automatic IDs are coordinated through a locked cache file. @max_id is the
 * inclusive upper bound and must be at least 1. */
ChiclePlacementCounter *chicle_placement_counter_new (guint max_id);

/* Explicit IDs form an in-process ascending sequence. This is used by
 * --image-id, where the caller supplies the first ID. */
ChiclePlacementCounter *chicle_placement_counter_new_with_start (guint first_id, guint max_id);

void chicle_placement_counter_destroy (ChiclePlacementCounter *counter);

guint chicle_placement_counter_get_next_id (ChiclePlacementCounter *counter);

G_END_DECLS

#endif /* __CHICLE_PLACEMENT_COUNTER_H__ */
